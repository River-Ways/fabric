/**
 * useWorkspaceSelection — the selected axis of the access model.
 * Selection is personal to a user AND a business; it can only remove tools
 * already authorized by plan and role gates.
 */
import { useState, useEffect, useCallback } from 'react'
import { supabase } from './supabase'
import { useAuth } from './AuthContext'
import { useActiveStaff, useBusiness } from './BusinessContext'
import { hasDirectStaffIdentityForBusiness } from './toolAccessPolicy'
import { logUsageEvent } from './useUsageTracking'
import { isSchemaAvailable, markSchemaUnavailable, isPermanentSchemaError } from './schemaAvailability'

const STORAGE_KEY = (userId: string, businessId: string) =>
  `avenize_workspace_selection_${userId}_${businessId}`
const TABLE = 'user_workspace_selections'

export interface WorkspaceSelectionState {
  selectedTools: string[]
  selectionCompleted: boolean
  loading: boolean
  toggleTool: (tool: string) => Promise<void>
  setSelectedTools: (tools: string[], completed?: boolean) => Promise<void>
  isToolSelected: (tool: string) => boolean
}

function readCache(
  userId: string,
  businessId: string,
  legacyHomeBusinessId?: string | null,
): { selectedTools: string[]; selectionCompleted: boolean } | null {
  try {
    let raw = localStorage.getItem(STORAGE_KEY(userId, businessId))
    // Migrate the former user-only cache only for the user's original home
    // business; never apply that old selection to a different subsidiary.
    if (!raw && businessId === legacyHomeBusinessId) {
      raw = localStorage.getItem(`avenize_workspace_selection_${userId}`)
    }
    if (!raw) return null
    const parsed = JSON.parse(raw)
    const value = {
      selectedTools: Array.isArray(parsed.selectedTools) ? parsed.selectedTools : [],
      selectionCompleted: !!parsed.selectionCompleted,
    }
    if (businessId === legacyHomeBusinessId) writeCache(userId, businessId, value.selectedTools, value.selectionCompleted)
    return value
  } catch {
    return null
  }
}

function writeCache(userId: string, businessId: string, selectedTools: string[], selectionCompleted: boolean) {
  try {
    localStorage.setItem(STORAGE_KEY(userId, businessId), JSON.stringify({ selectedTools, selectionCompleted }))
  } catch {
    /* ignore storage/quota errors */
  }
}

export function useWorkspaceSelection(): WorkspaceSelectionState {
  const { staff, session } = useAuth()
  const userId = staff?.user_id ?? session?.user?.id ?? ''
  const { activeStaff, businessId, loading: activeStaffLoading } = useActiveStaff()
  const { loading: businessLoading } = useBusiness()
  const selectionKey = userId && businessId ? `${userId}:${businessId}` : ''
  const [selectedToolsState, setSelectedToolsState] = useState<string[]>([])
  const [selectionCompletedState, setSelectionCompletedState] = useState(false)
  const [loadedKey, setLoadedKey] = useState('')
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    if (businessLoading || activeStaffLoading) {
      setLoading(true)
      return
    }
    if (!userId || !businessId || !hasDirectStaffIdentityForBusiness(activeStaff, businessId)) {
      setSelectedToolsState([])
      setSelectionCompletedState(false)
      setLoadedKey(selectionKey)
      setLoading(false)
      return
    }

    let cancelled = false
    setLoadedKey('')
    setLoading(true)
    const cached = readCache(userId, businessId, staff?.business_id)
    if (cached) {
      setSelectedToolsState(cached.selectedTools)
      setSelectionCompletedState(cached.selectionCompleted)
      setLoadedKey(selectionKey)
    }

    ;(async () => {
      if (!isSchemaAvailable(TABLE)) {
        if (!cached && !cancelled) {
          setSelectedToolsState([])
          setSelectionCompletedState(false)
        }
        if (!cancelled) {
          setLoadedKey(selectionKey)
          setLoading(false)
        }
        return
      }

      try {
        const { data, error } = await supabase
          .from(TABLE)
          .select('selected_tools, selection_completed')
          .eq('user_id', userId)
          .eq('business_id', businessId)
          .maybeSingle()
        if (cancelled) return
        if (error && isPermanentSchemaError(error)) markSchemaUnavailable(TABLE)
        if (error) {
          if (!cached) {
            setSelectedToolsState([])
            setSelectionCompletedState(false)
          }
          setLoadedKey(selectionKey)
          setLoading(false)
          return
        }

        if (data) {
          const tools = Array.isArray(data.selected_tools) ? data.selected_tools : []
          const completed = !!data.selection_completed
          setSelectedToolsState(tools)
          setSelectionCompletedState(completed)
          writeCache(userId, businessId, tools, completed)
        } else {
          setSelectedToolsState([])
          setSelectionCompletedState(false)
          writeCache(userId, businessId, [], false)
        }
        setLoadedKey(selectionKey)
      } catch {
        if (!cancelled) {
          if (!cached) {
            setSelectedToolsState([])
            setSelectionCompletedState(false)
          }
          setLoadedKey(selectionKey)
        }
      } finally {
        if (!cancelled) setLoading(false)
      }
    })()

    return () => { cancelled = true }
  }, [userId, businessId, selectionKey, businessLoading, activeStaffLoading, activeStaff?.id, staff?.business_id])

  const persist = useCallback(async (tools: string[], completed: boolean) => {
    if (!userId || !businessId || !hasDirectStaffIdentityForBusiness(activeStaff, businessId)) return
    writeCache(userId, businessId, tools, completed)
    if (!isSchemaAvailable(TABLE)) return
    try {
      const { error } = await supabase
        .from(TABLE)
        .upsert(
          {
            user_id: userId,
            business_id: businessId,
            selected_tools: tools,
            selection_completed: completed,
          },
          { onConflict: 'user_id,business_id' },
        )
      if (error && isPermanentSchemaError(error)) markSchemaUnavailable(TABLE)
    } catch {
      /* DB may be unavailable; the business-scoped cache remains non-blocking */
    }
  }, [userId, businessId, activeStaff?.id, activeStaff?.business_id])

  const toggleTool = useCallback(async (tool: string) => {
    const wasSelected = selectedTools.includes(tool)
    const next = wasSelected ? selectedTools.filter((item) => item !== tool) : [...selectedTools, tool]
    // Keep React state updaters pure: persistence and telemetry run once per
    // user action, not inside an updater that StrictMode may invoke twice.
    setSelectedToolsState(next)
    setSelectionCompletedState(true)
    void persist(next, true)
    if (businessId && activeStaff?.id) {
      logUsageEvent({
        businessId,
        staffId: activeStaff.id,
        moduleKey: 'workspace',
        action: wasSelected ? 'tool_deselect' : 'tool_select',
        context: { tool },
      })
    }
  }, [selectedTools, persist, businessId, activeStaff?.id])

  const setSelectedTools = useCallback(async (tools: string[], completed = true) => {
    setSelectedToolsState(tools)
    setSelectionCompletedState(completed)
    await persist(tools, completed)
  }, [persist])

  const visible = loadedKey === selectionKey && Boolean(selectionKey)
  const selectedTools = visible ? selectedToolsState : []
  const selectionCompleted = visible ? selectionCompletedState : false
  const isToolSelected = useCallback((tool: string) => {
    if (!selectionCompleted || selectedTools.length === 0) return true
    return selectedTools.includes(tool)
  }, [selectedTools, selectionCompleted])

  return {
    selectedTools,
    selectionCompleted,
    loading: businessLoading || activeStaffLoading || loading || !visible,
    toggleTool,
    setSelectedTools,
    isToolSelected,
  }
}

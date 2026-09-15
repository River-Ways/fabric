import { useCallback, useEffect, useMemo, useState } from 'react'
import { AlertTriangle, CheckCircle2, ClipboardCheck, Clock3, DollarSign, FileWarning, History, RefreshCw, ShieldCheck, Ship, UserRoundCheck, Users, XCircle } from 'lucide-react'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import { supabase } from '@/lib/supabase'
import { useBusiness } from '@/lib/BusinessContext'

type DeskId = 'port' | 'coi' | 'churn'
type CaseStatus = 'open' | 'acknowledged' | 'in_progress' | 'resolved' | 'dismissed'
type Severity = 'low' | 'medium' | 'high' | 'critical'

type DeskCase = {
  id: string
  business_id: string
  desk: DeskId
  signal_type: string
  status: CaseStatus
  severity: Severity
  title: string
  description: string | null
  amount_at_risk: number
  currency: string
  owner_user_id: string | null
  source_type: string | null
  source_id: string | null
  due_at: string | null
  resolved_at: string | null
  root_cause: string | null
  next_action: string | null

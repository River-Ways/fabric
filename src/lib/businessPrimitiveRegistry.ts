/**
 * Avenize Business OS — canonical first-class system primitives.
 *
 * This is a contract registry, not a second data model. Domain tables, RLS,
 * event bus, workflow engines and AI services remain authoritative. The
 * registry exists so new work composes existing primitives instead of creating
 * parallel islands.
 */

export const AVENIZE_SYSTEM_PRIMITIVES = [
  'person',
  'organization',
  'identity',
  'relationship',
  'business_object',
  'activity',
  'business_event',
  'timeline',
  'task',
  'assignment',
  'ownership',
  'team',
  'role',
  'permission',
  'approval',
  'workflow',
  'automation',
  'notification',
  'conversation',
  'document',
  'attachment',
  'comment',
  'tag',
  'custom_field',
  'saved_view',
  'search',
  'command',
  'goal',
  'metric',
  'money',
  'asset',
  'calendar_event',
  'location',
  'status',
  'priority',
  'audit_record',
  'integration',
  'connection',
  'ai_agent',
  'ai_memory',
  'business_context',
  'attention_item',
  'presence',
  'provenance',
] as const

export type AvenizeSystemPrimitive = typeof AVENIZE_SYSTEM_PRIMITIVES[number]

export interface PrimitiveContract {
  id: AvenizeSystemPrimitive
  canonicalSources: readonly string[]
  reusableAcross: readonly string[]
}

/**
 * Canonical sources for the primitives that are most frequently duplicated.
 * Keep this list intentionally small and compositional.
 */
export const AVENIZE_PRIMITIVE_CONTRACTS: readonly PrimitiveContract[] = [
  { id: 'person', canonicalSources: ['staff', 'contacts'], reusableAcross: ['HR', 'CRM', 'Projects', 'Meetings', 'Approvals', 'AI'] },
  { id: 'organization', canonicalSources: ['businesses', 'organizations'], reusableAcross: ['CRM', 'Finance', 'HR', 'Projects', 'Marketing'] },
  { id: 'identity', canonicalSources: ['AuthContext', 'get_current_staff', 'my_context'], reusableAcross: ['all authenticated surfaces'] },
  { id: 'relationship', canonicalSources: ['business_objects', 'business_object_relations', 'business_relationships'], reusableAcross: ['records', 'search', 'AI', 'automation'] },
  { id: 'business_object', canonicalSources: ['business_objects', 'authoritative domain tables', 'businessObject', 'BusinessObjectCard', 'business_search'], reusableAcross: ['all modules', 'AI answers', 'search', 'relationships', 'activity'] },
  { id: 'activity', canonicalSources: ['activity_timeline', 'comments', 'usage_events'], reusableAcross: ['all records'] },
  { id: 'business_event', canonicalSources: ['business_events', 'record_business_capture'], reusableAcross: ['automation', 'analytics', 'AI', 'audit'] },
  { id: 'timeline', canonicalSources: ['activity_timeline'], reusableAcross: ['people', 'companies', 'deals', 'projects', 'finance'] },
  { id: 'task', canonicalSources: ['tasks'], reusableAcross: ['all work surfaces'] },
  { id: 'assignment', canonicalSources: ['staff_assignments', 'record owner fields'], reusableAcross: ['all owned work'] },
  { id: 'ownership', canonicalSources: ['owner_id fields', 'business ownership rules'], reusableAcross: ['records', 'tasks', 'deals', 'projects', 'assets', 'approvals'] },
  { id: 'workflow', canonicalSources: ['workflows', 'automations', 'automation_runs'], reusableAcross: ['operations', 'finance', 'HR', 'marketing'] },
  { id: 'approval', canonicalSources: ['approval_actions', 'existing approval engines'], reusableAcross: ['finance', 'HR', 'procurement', 'AI'] },
  { id: 'notification', canonicalSources: ['notifications', 'event-driven notification system'], reusableAcross: ['all attention surfaces'] },
  { id: 'document', canonicalSources: ['company_documents', 'storage buckets'], reusableAcross: ['all modules'] },
  { id: 'attachment', canonicalSources: ['file_attachments', 'capture_attachments', 'domain attachment metadata'], reusableAcross: ['comments', 'records', 'meetings', 'capture', 'documents'] },
  { id: 'custom_field', canonicalSources: ['business_object_fields'], reusableAcross: ['records', 'views', 'search', 'automation', 'AI'] },
  { id: 'saved_view', canonicalSources: ['saved_searches', 'business_object_views'], reusableAcross: ['tables', 'boards', 'calendar', 'lists'] },
  { id: 'search', canonicalSources: ['business_search', 'CommandPalette'], reusableAcross: ['all authenticated surfaces'] },
  { id: 'command', canonicalSources: ['CommandPalette', 'KeyboardShortcuts'], reusableAcross: ['all authenticated surfaces'] },
  { id: 'goal', canonicalSources: ['user_goals', 'metric_definitions'], reusableAcross: ['My Avenize', 'executive intelligence'] },
  { id: 'metric', canonicalSources: ['metric_definitions', 'current_metrics'], reusableAcross: ['dashboards', 'goals', 'AI', 'alerts'] },
  { id: 'money', canonicalSources: ['accounts', 'transactions', 'invoices', 'payments'], reusableAcross: ['Finance', 'CRM', 'Projects', 'Marketing'] },
  { id: 'asset', canonicalSources: ['assets', 'asset_categories'], reusableAcross: ['Operations', 'Finance', 'People'] },
  { id: 'calendar_event', canonicalSources: ['meetings', 'calendar events'], reusableAcross: ['Meetings', 'Projects', 'People', 'CRM'] },
  { id: 'audit_record', canonicalSources: ['audit trail', 'row-change triggers'], reusableAcross: ['all governed mutations'] },
  { id: 'integration', canonicalSources: ['platform_integrations', 'API gateway'], reusableAcross: ['all modules'] },
  { id: 'ai_agent', canonicalSources: ['ai_agents', 'Sarah action layer', 'AiAnswer', 'aiMessageState'], reusableAcross: ['AI', 'automation', 'Sarah surfaces'] },
  { id: 'ai_memory', canonicalSources: ['organizational_memory', 'user_ai_memory'], reusableAcross: ['Sarah', 'personal experience'] },
  { id: 'business_context', canonicalSources: ['my_context', 'context graph', 'governed metrics'], reusableAcross: ['navigation', 'records', 'AI', 'executive intelligence'] },
  { id: 'attention_item', canonicalSources: ['responsibility-scoped notification summaries', 'recommendations'], reusableAcross: ['My Day', 'notifications', 'Sarah'] },
  { id: 'presence', canonicalSources: ['user/session/meeting state'], reusableAcross: ['People', 'Meetings', 'collaboration'] },
  { id: 'provenance', canonicalSources: ['capture provenance labels', 'business events', 'audit records'], reusableAcross: ['AI', 'capture', 'analytics', 'audit', 'executive intelligence'] },
] as const

export function isAvenizeSystemPrimitive(value: string): value is AvenizeSystemPrimitive {
  return (AVENIZE_SYSTEM_PRIMITIVES as readonly string[]).includes(value)
}

export function getPrimitiveContract(id: AvenizeSystemPrimitive) {
  return AVENIZE_PRIMITIVE_CONTRACTS.find(contract => contract.id === id)
}

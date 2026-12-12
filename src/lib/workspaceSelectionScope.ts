/**
 * Personal workspace preferences are scoped to a membership, not just an
 * authentication identity. One person can belong to multiple businesses and
 * must be able to curate a different tool stack in each workspace.
 */
export function workspaceSelectionStorageKey(userId: string, businessId: string): string {
  return `avenize_workspace_selection_${userId}_${businessId}`
}

export const WORKSPACE_SELECTION_CONFLICT_TARGET = 'user_id,business_id'

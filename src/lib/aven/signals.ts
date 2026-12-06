import type { AvenMood } from '../../components/AvenCompanion'

export type AvenEvent =
  | 'none'
  | 'task_completed'
  | 'milestone_reached'
  | 'deadline_at_risk'
  | 'workflow_failed'
  | 'new_insight'
  | 'action_ready'

export type AvenSignal = {
  mood: AvenMood
  message: string
  priority: 'ambient' | 'attention'
}

/** Maps trusted, already-authorized domain event names to restrained companion language.
 * Do not pass raw user text, database rows, or agent-generated messages through this mapper.
 */
export function getAvenSignal(event: AvenEvent): AvenSignal {
  switch (event) {
    case 'task_completed':
      return { mood: 'encouraging', message: 'One more task is complete. Nice progress.', priority: 'ambient' }
    case 'milestone_reached':
      return { mood: 'celebrating', message: 'You reached an important milestone.', priority: 'ambient' }
    case 'deadline_at_risk':
      return { mood: 'concerned', message: 'A deadline may be at risk. Review it when you are ready.', priority: 'attention' }
    case 'workflow_failed':
      return { mood: 'concerned', message: 'A workflow did not complete. You can review the issue before retrying.', priority: 'attention' }
    case 'new_insight':
      return { mood: 'curious', message: 'There is a new insight worth exploring.', priority: 'ambient' }
    case 'action_ready':
      return { mood: 'confident', message: 'A next step is ready when you are.', priority: 'ambient' }
    default:
      return { mood: 'calm', message: 'I’m here when you need a hand.', priority: 'ambient' }
  }
}

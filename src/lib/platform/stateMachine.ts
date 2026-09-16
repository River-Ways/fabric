export type Transition<S extends string> = {
  from: S | '*'
  to: S
  event: string
  guard?: (context: unknown) => boolean
}

export type StateMachineDefinition<S extends string> = {
  initial: S
  terminal?: readonly S[]
  transitions: readonly Transition<S>[]
}

export type TransitionResult<S extends string> = {
  from: S
  to: S
  event: string
}

export function transition<S extends string>(
  definition: StateMachineDefinition<S>,
  state: S,
  event: string,
  context: unknown = undefined,
): TransitionResult<S> {
  if (definition.terminal?.includes(state)) {
    throw new Error(`Cannot transition terminal state: ${state}`)
  }

  const rule = definition.transitions.find(
    (candidate) =>
      candidate.event === event &&
      (candidate.from === '*' || candidate.from === state) &&
      (candidate.guard ? candidate.guard(context) : true),
  )

  if (!rule) throw new Error(`Invalid transition: ${state} -> ${event}`)
  return { from: state, to: rule.to, event }
}

export function canTransition<S extends string>(
  definition: StateMachineDefinition<S>,
  state: S,
  event: string,
  context: unknown = undefined,
): boolean {
  try {
    transition(definition, state, event, context)
    return true
  } catch {
    return false
  }
}

export const AVENIZE_BUSINESS_LIFECYCLES = {
  demand: {
    initial: 'lead',
    transitions: [
      { from: 'lead', to: 'request', event: 'request_created' },
      { from: 'request', to: 'quote', event: 'quote_created' },
      { from: 'quote', to: 'accepted', event: 'quote_accepted' },
      { from: 'quote', to: 'lost', event: 'quote_lost' },
      { from: 'accepted', to: 'order', event: 'order_created' },
      { from: 'order', to: 'paid', event: 'payment_completed' },
      { from: 'paid', to: 'revenue', event: 'revenue_recognized' },
    ],
    terminal: ['lost', 'revenue'],
  },
  workday: {
    initial: 'not_started',
    transitions: [
      { from: 'not_started', to: 'working', event: 'check_in' },
      { from: 'working', to: 'on_break', event: 'break_start' },
      { from: 'on_break', to: 'working', event: 'break_end' },
      { from: 'working', to: 'checked_out', event: 'check_out' },
    ],
    terminal: ['checked_out'],
  },
  payment: {
    initial: 'initiated',
    transitions: [
      { from: 'initiated', to: 'pending', event: 'submitted' },
      { from: 'pending', to: 'verified', event: 'verified' },
      { from: 'pending', to: 'failed', event: 'failed' },
      { from: 'verified', to: 'settled', event: 'settled' },
    ],
    terminal: ['settled', 'failed'],
  },
} as const

export type DemandState = keyof typeof AVENIZE_BUSINESS_LIFECYCLES.demand extends never ? never :
  'lead' | 'request' | 'quote' | 'accepted' | 'order' | 'paid' | 'revenue' | 'lost'

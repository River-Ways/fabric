import { describe, expect, it } from 'vitest'
import { render, screen } from '@testing-library/react'
import { AsyncState, resolveAsyncStatus } from '../../../src/components/AsyncState'

describe('resolveAsyncStatus', () => {
  it('keeps loading ahead of every terminal state', () => {
    expect(resolveAsyncStatus({ loading: true, hasData: false })).toBe('loading')
    expect(resolveAsyncStatus({ loading: true, error: new Error('network'), hasData: true })).toBe('loading')
  })

  it('distinguishes error from empty data', () => {
    expect(resolveAsyncStatus({ loading: false, error: new Error('network'), hasData: false })).toBe('error')
    expect(resolveAsyncStatus({ loading: false, hasData: false })).toBe('empty')
  })

  it('returns success only when loading is complete and data exists', () => {
    expect(resolveAsyncStatus({ loading: false, hasData: true })).toBe('success')
  })
})

describe('AsyncState', () => {
  it('renders a page skeleton while loading', () => {
    render(
      <AsyncState loading error={null} hasData={false}>
        <span>real content</span>
      </AsyncState>,
    )

    expect(screen.queryByText('real content')).not.toBeInTheDocument()
    expect(screen.getByText('Loading…')).toBeInTheDocument()
  })

  it('renders an actionable empty state when data is absent', () => {
    render(
      <AsyncState
        loading={false}
        error={null}
        hasData={false}
        emptyTitle="No leads yet"
        emptyDescription="Add your first lead to start building the pipeline."
        onEmpty={() => {}}
        emptyActionLabel="Add lead"
      >
        <span>real content</span>
      </AsyncState>,
    )

    expect(screen.getByText('No leads yet')).toBeInTheDocument()
    expect(screen.getByText('Add lead')).toBeInTheDocument()
    expect(screen.queryByText('real content')).not.toBeInTheDocument()
  })

  it('renders a recoverable error state', () => {
    render(
      <AsyncState
        loading={false}
        error={new Error('Connection lost')}
        hasData={false}
        onRetry={() => {}}
      >
        <span>real content</span>
      </AsyncState>,
    )

    expect(screen.getByText('We hit a snag')).toBeInTheDocument()
    expect(screen.getByText('Connection lost')).toBeInTheDocument()
    expect(screen.getByRole('button', { name: /try again/i })).toBeInTheDocument()
  })

  it('renders real content on success', () => {
    render(
      <AsyncState loading={false} error={null} hasData>
        <span>real content</span>
      </AsyncState>,
    )

    expect(screen.getByText('real content')).toBeInTheDocument()
  })
})

import { formatTime, formatDate } from '../lib/format'
import { useState, useEffect, useRef } from 'react'
import { supabase } from '../lib/supabase'
import { useActiveStaff } from '../lib/BusinessContext'
import { useToast } from '../components/Toast'
import FeatureSuggestions from '../components/FeatureSuggestions'
import {
  ChevronLeft, ChevronRight, Plus, Clock,
  MapPin, X
} from 'lucide-react'

type Event = {
  id: string
  title: string
  description: string | null
  event_type: 'event' | 'meeting' | 'deadline' | 'reminder'
  start_time: string
  end_time: string | null
  all_day: boolean
  location: string | null
  status: string
  organizer_name: string | null
  attendees?: Array<{ staff_id: string; name?: string; email?: string; status?: string }>
}

type StaffMember = {
  id: string
  full_name: string | null
  name: string
}

const DAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December']

function localDateInput(date: Date) {
  const year = date.getFullYear()
  const month = String(date.getMonth() + 1).padStart(2, '0')
  const day = String(date.getDate()).padStart(2, '0')
  return `${year}-${month}-${day}`
}

function localDateTimeToIso(date: string, time: string) {
  return new Date(`${date}T${time}`).toISOString()
}

const EVENT_COLORS = {
  event: { bg: 'bg-[var(--av-primary-soft)]', border: 'border-[var(--av-primary-soft)]', text: 'text-[var(--av-primary)]' },
  meeting: { bg: 'bg-[var(--av-primary-soft)]', border: 'border-[var(--av-border-strong)]', text: 'text-[var(--av-primary)]' },
  deadline: { bg: 'bg-[var(--av-danger-soft)]', border: 'border-[var(--av-danger)]', text: 'text-[var(--av-danger)]' },
  reminder: { bg: 'bg-amber-100', border: 'border-[var(--av-warning)]/40', text: 'text-[var(--av-warning)]' },
}

export default function Calendar() {
  const { activeStaff, businessId } = useActiveStaff()
  const businessIdRef = useRef<string | null>(businessId); businessIdRef.current = businessId
  const { showToast } = useToast()
  const [events, setEvents] = useState<Event[]>([])
  const [staffMembers, setStaffMembers] = useState<StaffMember[]>([])
  const [,setLoading] = useState(true)
  const [currentDate, setCurrentDate] = useState(new Date())
  const [selectedDate, setSelectedDate] = useState<Date | null>(null)
  const [showEventModal, setShowEventModal] = useState(false)
  const [editingEvent, setEditingEvent] = useState<Event | null>(null)

  // New event form
  const [eventTitle, setEventTitle] = useState('')
  const [eventDescription, setEventDescription] = useState('')
  const [eventType, setEventType] = useState<Event['event_type']>('event')
  const [startDate, setStartDate] = useState('')
  const [startTime, setStartTime] = useState('09:00')
  const [endTime, setEndTime] = useState('10:00')
  const [allDay, setAllDay] = useState(false)
  const [location, setLocation] = useState('')
  const [attendees, setAttendees] = useState<string[]>([])

  const loadEvents = async () => {
    const requestedBusinessId = businessId
    setEvents([]); setStaffMembers([]); setLoading(true)

    // Load events for the current month via RPC, falling back to empty state.
    if (!requestedBusinessId) {
      setEvents([])
      setStaffMembers([])
      setLoading(false)
      return
    }

    try {
      const startOfMonth = new Date(currentDate.getFullYear(), currentDate.getMonth(), 1)
      const endOfMonth = new Date(currentDate.getFullYear(), currentDate.getMonth() + 1, 0, 23, 59, 59)

      const { data, error: eventsError } = await supabase.rpc('get_events_in_range', {
        p_business_id: requestedBusinessId,
        p_start_date: startOfMonth.toISOString(),
        p_end_date: endOfMonth.toISOString(),
      })

      if (eventsError) throw eventsError

      const { data: staffData, error: staffError } = await supabase.from('staff').select('id, full_name, name').eq('business_id', requestedBusinessId).or('active.is.null,active.eq.true').or('is_active.is.null,is_active.eq.true')

      if (staffError) throw staffError
      if (businessIdRef.current !== requestedBusinessId) return
      if (data && Array.isArray(data)) {
        setEvents(data as Event[])
      }
      if (staffData) {
        setStaffMembers(staffData as StaffMember[])
      }
    } catch (error) {
      if (businessIdRef.current === requestedBusinessId) {
        setEvents([])
        setStaffMembers([])
        showToast(error instanceof Error ? `Calendar could not load: ${error.message}` : 'Calendar could not load. Please retry.', 'error')
      }
    }
    if (businessIdRef.current === requestedBusinessId) setLoading(false)
  }

  useEffect(() => { void loadEvents() }, [currentDate, businessId])

  const getDaysInMonth = (date: Date) => {
    const year = date.getFullYear()
    const month = date.getMonth()
    const firstDay = new Date(year, month, 1)
    const lastDay = new Date(year, month + 1, 0)
    const days: (Date | null)[] = []

    // Padding for first week
    for (let i = 0; i < firstDay.getDay(); i++) {
      days.push(null)
    }

    // Days of month
    for (let i = 1; i <= lastDay.getDate(); i++) {
      days.push(new Date(year, month, i))
    }

    return days
  }

  const getEventsForDate = (date: Date) => {
    return events.filter((e) => {
      const eventDate = new Date(e.start_time)
      return eventDate.toDateString() === date.toDateString()
    })
  }

  const prevMonth = () => {
    setCurrentDate(new Date(currentDate.getFullYear(), currentDate.getMonth() - 1, 1))
  }

  const nextMonth = () => {
    setCurrentDate(new Date(currentDate.getFullYear(), currentDate.getMonth() + 1, 1))
  }

  const goToToday = () => {
    setCurrentDate(new Date())
    setSelectedDate(new Date())
  }

  const openNewEvent = (date?: Date) => {
    if (!activeStaff?.id) {
      showToast('A staff profile in this business is required to host a new calendar event. You can still view and update existing events.', 'error')
      return
    }
    const d = date || new Date()
    setEditingEvent(null)
    setEventTitle('')
    setEventDescription('')
    setEventType('event')
    setStartDate(localDateInput(d))
    setStartTime('09:00')
    setEndTime('10:00')
    setAllDay(false)
    setLocation('')
    setAttendees([])
    setShowEventModal(true)
  }

  const openEditEvent = async (event: Event) => {
    setEditingEvent(event)
    setEventTitle(event.title)
    setEventDescription(event.description || '')
    setEventType(event.event_type)
    const start = new Date(event.start_time)
    setStartDate(localDateInput(start))
    setStartTime(start.toTimeString().slice(0, 5))
    setAllDay(event.all_day)
    setLocation(event.location || '')
    setAttendees([])
    const { data: eventDetails, error } = await supabase.from('events').select('attendees').eq('id', event.id).eq('business_id', businessId).maybeSingle()
    if (error) { showToast('Could not load meeting participants.', 'error'); return }
    const savedAttendees = Array.isArray(eventDetails?.attendees) ? eventDetails.attendees : []
    setAttendees(savedAttendees.map((item: any) => item?.staff_id).filter((id: unknown): id is string => typeof id === 'string'))
    setShowEventModal(true)
  }

  const saveEvent = async () => {
    if (!businessId || !activeStaff?.id) return
    if (!eventTitle.trim()) {
      showToast('Enter event title', 'error')
      return
    }

    const startDateTime = localDateTimeToIso(startDate, allDay ? '00:00:00' : `${startTime}:00`)
    const endDateTime = localDateTimeToIso(startDate, allDay ? '23:59:59' : `${endTime}:00`)

    if (!startDate || (!allDay && endTime <= startTime)) {
      showToast('Choose a valid date and an end time after the start time.', 'error')
      return
    }
    const attendeeRecords = staffMembers.filter(person => attendees.includes(person.id)).map(person => ({ staff_id: person.id, name: person.full_name || person.name || 'Team member', email: null, status: 'pending' }))

    if (editingEvent) {
      // Update
      const { error } = await supabase
        .from('events')
        .update({
          title: eventTitle,
          description: eventDescription,
          event_type: eventType,
          start_time: startDateTime,
          end_time: endDateTime,
          all_day: allDay,
          location,
          attendees: attendeeRecords,
        })
        .eq('id', editingEvent.id).eq('business_id', businessId)

      if (error) {
        showToast('Failed to update event', 'error')
      } else {
        showToast('Event updated!', 'success')
        setShowEventModal(false)
        loadEvents()
      }
    } else {
      // Create
      const { error } = await supabase.from('events').insert({
        business_id: businessId,
        title: eventTitle,
        description: eventDescription,
        event_type: eventType,
        start_time: startDateTime,
        end_time: endDateTime,
        all_day: allDay,
        location,
        organizer_id: activeStaff.id,
        attendees: attendeeRecords,
      })

      if (error) {
        showToast('Failed to create event', 'error')
      } else {
        showToast('Event created!', 'success')
        setShowEventModal(false)
        loadEvents()
      }
    }
  }

  const deleteEvent = async () => {
    if (!businessId || !editingEvent) return
    if (!confirm('Delete this event?')) return

    const { error } = await supabase.from('events').delete().eq('id', editingEvent.id).eq('business_id', businessId)
    if (error) { showToast('Could not delete the event. Please try again.', 'error'); return }
    showToast('Event deleted', 'info')
    setShowEventModal(false)
    loadEvents()
  }

  const days = getDaysInMonth(currentDate)
  const today = new Date()

  return (
    <div className="pb-20">
      <div className="flex items-center justify-between mb-6">
        <div>
          <h1 className="text-xl font-medium text-[var(--av-text)]">Calendar</h1>
          <p className="text-sm text-[var(--av-text)] mt-0.5">
            {MONTHS[currentDate.getMonth()]} {currentDate.getFullYear()}
          </p>
        </div>
        <div className="flex items-center gap-2">
          <button
            onClick={prevMonth}
            className="p-2 rounded-xl hover:bg-black/[0.05]"
          >
            <ChevronLeft size={20} />
          </button>
          <button
            onClick={goToToday}
            className="px-3 py-1.5 rounded-lg border border-[var(--av-border)] text-sm hover:bg-[var(--av-surface-3)]"
          >
            Today
          </button>
          <button
            onClick={nextMonth}
            className="p-2 rounded-xl hover:bg-black/[0.05]"
          >
            <ChevronRight size={20} />
          </button>
          <button
            onClick={() => openNewEvent()}
            disabled={!activeStaff?.id}
            title={!activeStaff?.id ? "A staff profile in this business is required to host a calendar event." : undefined}
            className="flex items-center gap-1.5 px-4 py-2 rounded-lg avenize-gradient text-white text-sm font-medium disabled:opacity-40 disabled:cursor-not-allowed"
          >
            <Plus size={16} />
            New Event
          </button>
        </div>
      </div>

      {/* Calendar Grid */}
      <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border-strong)]/[0.06] overflow-hidden">
        {/* Day Headers */}
        <div className="grid grid-cols-7 border-b border-[var(--av-border-strong)]/[0.06]">
          {DAYS.map((day) => (
            <div key={day} className="px-3 py-2 text-center text-xs font-medium text-[var(--av-text)] uppercase">
              {day}
            </div>
          ))}
        </div>

        {/* Calendar Days */}
        <div className="grid grid-cols-7">
          {days.map((date, i) => {
            if (!date) {
              return <div key={`empty-${i}`} className="min-h-[100px] border-b border-r border-[var(--av-border-strong)]/[0.04]" />
            }

            const dayEvents = getEventsForDate(date)
            const isToday = date.toDateString() === today.toDateString()
            const isSelected = selectedDate?.toDateString() === date.toDateString()

            return (
              <div
                key={date.toISOString()}
                onClick={() => setSelectedDate(date)}
                className={`min-h-[100px] border-b border-r border-[var(--av-border-strong)]/[0.04] p-1 cursor-pointer hover:bg-[var(--av-surface-3)] transition-colors ${
                  isSelected ? 'bg-[var(--av-primary-subtle)]' : ''
                }`}
              >
                <div className="flex justify-between items-start">
                  <span
                    className={`w-7 h-7 rounded-full flex items-center justify-center text-sm ${
                      isToday
                        ? 'avenize-gradient text-white'
                        : 'text-[var(--av-text)]/60'
                    }`}
                  >
                    {date.getDate()}
                  </span>
                  <button
                    onClick={(e) => {
                      e.stopPropagation()
                      openNewEvent(date)
                    }}
                    className="p-1 rounded hover:bg-black/[0.05] opacity-0 group-hover:opacity-100"
                  >
                    <Plus size={12} />
                  </button>
                </div>

                {/* Events */}
                <div className="mt-1 space-y-1">
                  {dayEvents.slice(0, 3).map((event) => {
                    const color = EVENT_COLORS[event.event_type] || EVENT_COLORS.event
                    return (
                      <button
                        key={event.id}
                        onClick={(e) => {
                          e.stopPropagation()
                          openEditEvent(event)
                        }}
                        className={`w-full px-1.5 py-0.5 rounded text-xs truncate ${color.bg} ${color.text} text-left hover:opacity-80`}
                      >
                        {event.title}
                      </button>
                    )
                  })}
                  {dayEvents.length > 3 && (
                    <p className="text-xs text-[var(--av-text)] pl-1">+{dayEvents.length - 3} more</p>
                  )}
                </div>
              </div>
            )
          })}
        </div>
      </div>

      {/* Selected Date Events */}
      {selectedDate && (
        <div className="mt-6 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border-strong)]/[0.06] p-6">
          <div className="flex items-center justify-between mb-4">
            <h2 className="font-medium">
              {formatDate(selectedDate, { weekday: 'long', month: 'long', day: 'numeric' })}
            </h2>
            <button
              onClick={() => openNewEvent(selectedDate)}
              className="text-sm text-[var(--av-primary)] hover:underline"
            >
              + Add event
            </button>
          </div>

          {getEventsForDate(selectedDate).length === 0 ? (
            <p className="text-sm text-[var(--av-text)]">No events scheduled</p>
          ) : (
            <div className="space-y-3">
              {getEventsForDate(selectedDate).map((event) => {
                const color = EVENT_COLORS[event.event_type] || EVENT_COLORS.event
                const start = new Date(event.start_time)
                const end = event.end_time ? new Date(event.end_time) : null

                return (
                  <button
                    key={event.id}
                    onClick={() => openEditEvent(event)}
                    className="w-full flex items-start gap-3 p-3 rounded-xl border border-[var(--av-border-strong)]/[0.06] hover:border-[var(--av-primary)] transition-colors text-left"
                  >
                    <div className={`w-1 h-full min-h-[40px] rounded-full ${color.bg.replace('100', '500')}`} />
                    <div className="flex-1">
                      <p className="font-medium">{event.title}</p>
                      <p className="text-sm text-[var(--av-text)]">
                        {!event.all_day && (
                          <span className="flex items-center gap-1">
                            <Clock size={12} />
                            {formatTime(start)}
                            {end && ` - ${formatTime(end)}`}
                          </span>
                        )}
                        {event.all_day && 'All day'}
                        {event.location && (
                          <span className="flex items-center gap-1 mt-1">
                            <MapPin size={12} />
                            {event.location}
                          </span>
                        )}
                      </p>
                    </div>
                    <span className={`text-xs px-2 py-0.5 rounded-full ${color.bg} ${color.text}`}>
                      {event.event_type}
                    </span>
                  </button>
                )
              })}
            </div>
          )}
        </div>
      )}

      {/* Event Modal */}
      {showEventModal && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
          <div className="bg-[var(--av-surface-elevated)] rounded-2xl w-full max-w-lg shadow-xl">
            <div className="px-6 py-4 border-b border-[var(--av-border-strong)]/[0.06] flex items-center justify-between">
              <h2 className="font-semibold">
                {editingEvent ? 'Edit Event' : 'New Event'}
              </h2>
              <button
                onClick={() => setShowEventModal(false)}
                className="p-2 hover:bg-black/[0.05] rounded-lg"
              >
                <X size={20} />
              </button>
            </div>

            <div className="p-6 space-y-4">
              {/* Title */}
              <div>
                <input
                  value={eventTitle}
                  onChange={(e) => setEventTitle(e.target.value)}
                  placeholder="Event title"
                  className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)] text-lg font-medium"
                />
              </div>

              {/* Type */}
              <div className="flex gap-2">
                {(['event', 'meeting', 'deadline', 'reminder'] as const).map((type) => (
                  <button
                    key={type}
                    onClick={() => setEventType(type)}
                    className={`flex-1 px-3 py-2 rounded-lg text-sm font-medium capitalize transition-colors ${
                      eventType === type
                        ? `${EVENT_COLORS[type].bg} ${EVENT_COLORS[type].text}`
                        : 'bg-black/[0.04] text-[var(--av-text)]/60'
                    }`}
                  >
                    {type}
                  </button>
                ))}
              </div>

              {/* Date & Time */}
              <div className="grid grid-cols-2 gap-4">
                <div>
                  <label className="text-xs text-[var(--av-text)] block mb-1">Date</label>
                  <input
                    type="date"
                    value={startDate}
                    onChange={(e) => setStartDate(e.target.value)}
                    className="w-full px-4 py-2 rounded-xl border border-[var(--av-border)]"
                  />
                </div>
                {!allDay && (
                  <div className="grid grid-cols-2 gap-2">
                    <div>
                      <label className="text-xs text-[var(--av-text)] block mb-1">Start</label>
                      <input
                        type="time"
                        value={startTime}
                        onChange={(e) => setStartTime(e.target.value)}
                        className="w-full px-4 py-2 rounded-xl border border-[var(--av-border)]"
                      />
                    </div>
                    <div>
                      <label className="text-xs text-[var(--av-text)] block mb-1">End</label>
                      <input
                        type="time"
                        value={endTime}
                        onChange={(e) => setEndTime(e.target.value)}
                        className="w-full px-4 py-2 rounded-xl border border-[var(--av-border)]"
                      />
                    </div>
                  </div>
                )}
              </div>

              <label className="flex items-center gap-2 cursor-pointer">
                <input
                  type="checkbox"
                  checked={allDay}
                  onChange={(e) => setAllDay(e.target.checked)}
                  className="rounded"
                />
                <span className="text-sm">All day event</span>
              </label>

              {/* Location */}
              <div>
                <label className="text-xs text-[var(--av-text)] block mb-1">Location</label>
                <input
                  value={location}
                  onChange={(e) => setLocation(e.target.value)}
                  placeholder="Add location or video link"
                  className="w-full px-4 py-2 rounded-xl border border-[var(--av-border)]"
                />
              </div>

              {/* Internal participants */}
              <div>
                <label className="text-xs text-[var(--av-text)] block mb-2">Participants</label>
                {staffMembers.length === 0 ? (
                  <p className="text-xs text-[var(--av-text)]/60">No active staff members are available in this business.</p>
                ) : (
                  <div className="max-h-36 overflow-y-auto rounded-xl border border-[var(--av-border)] p-2 space-y-1">
                    {staffMembers.map((person) => (
                      <label key={person.id} className="flex items-center gap-2 rounded-lg px-2 py-1.5 text-sm hover:bg-black/[0.04]">
                        <input
                          type="checkbox"
                          checked={attendees.includes(person.id)}
                          onChange={(event) => setAttendees((current) => event.target.checked ? [...new Set([...current, person.id])] : current.filter((id) => id !== person.id))}
                        />
                        <span>{person.full_name || person.name || 'Team member'}</span>
                      </label>
                    ))}
                  </div>
                )}
                <p className="text-xs text-[var(--av-text)]/60 mt-1">Participants are saved with the event in this business.</p>
              </div>

              {/* Description */}
              <div>
                <label className="text-xs text-[var(--av-text)] block mb-1">Description</label>
                <textarea
                  value={eventDescription}
                  onChange={(e) => setEventDescription(e.target.value)}
                  placeholder="Add details"
                  rows={3}
                  className="w-full px-4 py-2 rounded-xl border border-[var(--av-border)] resize-none"
                />
              </div>
            </div>

            <div className="px-6 py-4 border-t border-[var(--av-border-strong)]/[0.06] flex justify-between">
              {editingEvent ? (
                <button
                  onClick={deleteEvent}
                  className="px-4 py-2 rounded-lg text-[var(--av-danger)] hover:bg-[var(--av-danger-soft)]"
                >
                  Delete
                </button>
              ) : (
                <div />
              )}
              <div className="flex gap-2">
                <button
                  onClick={() => setShowEventModal(false)}
                  className="px-4 py-2 rounded-lg border border-[var(--av-border)]"
                >
                  Cancel
                </button>
                <button
                  onClick={saveEvent}
                  className="px-4 py-2 rounded-lg avenize-gradient text-white font-medium"
                >
                  {editingEvent ? 'Save Changes' : 'Create Event'}
                </button>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* Contextual Feature Suggestions */}
      <FeatureSuggestions suggestions={[
        { label: 'Meetings', path: '/app/meetings', description: 'Schedule meetings' },
        { label: 'Tasks', path: '/app/tasks', description: 'Create task deadlines' },
        { label: 'Chat', path: '/app/chat', description: 'Discuss events' },
      ]} />
    </div>
  )
}

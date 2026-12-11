// Public Appointments Page
// Unauthenticated customer booking

import { formatDate, formatCurrency } from '../lib/format'
import { useState, useEffect, useRef } from 'react'
import { useParams, useSearchParams } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { formatLocalBookingDate, getBusinessDateTime, getBusinessDayBounds } from '../lib/publicBookingDate'
import {
  Calendar, CheckCircle2,
  AlertCircle, ChevronLeft, ChevronRight, Loader2
} from 'lucide-react'

interface Service {
  id: string
  name: string
  description?: string
  duration_minutes: number
  price?: number
  color?: string
}

interface TimeSlot {
  time: string
  available: boolean
}

interface BusyWindow {
  start_time: string
  end_time: string
}

interface BookingForm {
  service_id: string
  staff_id?: string
  date: string
  time: string
  name: string
  email: string
  phone: string
  notes?: string
}

const TIME_SLOTS = [
  '09:00', '09:30', '10:00', '10:30', '11:00', '11:30',
  '12:00', '12:30', '13:00', '13:30', '14:00', '14:30',
  '15:00', '15:30', '16:00', '16:30', '17:00'
]

export default function PublicAppointmentsPage() {
  const { slug } = useParams<{ slug?: string }>()
  const [searchParams] = useSearchParams()

  const [business, setBusiness] = useState<any>(null)
  const [services, setServices] = useState<Service[]>([])
  const [loading, setLoading] = useState(true)
  const [step, setStep] = useState(1)

  // Calendar state
  const [currentMonth, setCurrentMonth] = useState(new Date())
  const [selectedDate, setSelectedDate] = useState<Date | null>(null)
  const [availableSlots, setAvailableSlots] = useState<TimeSlot[]>([])

  // Form state
  const [form, setForm] = useState<BookingForm>({
    service_id: '',
    staff_id: '',
    date: '',
    time: '',
    name: '',
    email: '',
    phone: '',
    notes: '',
  })

  // Submission state
  const [submitting, setSubmitting] = useState(false)
  const [bookingRef, setBookingRef] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const businessRequestId = useRef(0)
  const availabilityRequestId = useRef(0)

  useEffect(() => {
    loadBusinessData()
  }, [slug])

  useEffect(() => {
    if (selectedDate) {
      loadAvailableSlots()
    }
  }, [selectedDate, form.service_id, form.staff_id])

  async function loadBusinessData() {
    const requestId = ++businessRequestId.current
    availabilityRequestId.current += 1
    setForm(prev => ({ ...prev, service_id: '', staff_id: '', date: '', time: '' }))
    setSelectedDate(null)
    setAvailableSlots([])
    setStep(1)
    setBookingRef(null)
    try {
      setLoading(true)
      setError(null)
      setBusiness(null)
      setServices([])

      if (!slug) {
        setBusiness(null)
        setServices([])
        setError('This booking page is unavailable. Please use the business booking link.')
        return
      }

      // Resolve one published business; public booking never selects an arbitrary tenant.
      const { data: resolvedBusiness, error: businessError } = await supabase
        .from('businesses')
        .select('id, name, slug, timezone')
        .eq('slug', slug)
        .maybeSingle()

      if (requestId !== businessRequestId.current) return
      if (businessError || !resolvedBusiness) {
        setBusiness(null)
        setServices([])
        setError('We could not load this booking page right now. Please try again shortly.')
        return
      }

      setBusiness(resolvedBusiness)

      // Keep the public catalogue tenant-scoped and limited to active services.
      const { data: servicesData, error: servicesError } = await supabase
        .from('services')
        .select('id, business_id, name, description, duration_minutes, price, color, is_active')
        .eq('business_id', resolvedBusiness.id)
        .eq('is_active', true)
        .order('name')

      if (requestId !== businessRequestId.current) return
      if (servicesError) {
        setBusiness(null)
        setServices([])
        setError('We could not load this business’s services right now. Please try again shortly.')
        return
      }

      setServices(servicesData ?? [])

      // Pre-select service from URL
      const serviceId = searchParams.get('service')
      if (serviceId && (servicesData ?? []).some(service => service.id === serviceId)) {
        setForm(prev => ({ ...prev, service_id: serviceId, date: '', time: '' }))
      }
    } catch (err) {
      if (requestId !== businessRequestId.current) return
      console.error('Error loading business data:', err)
      setError('Failed to load booking information')
    } finally {
      if (requestId === businessRequestId.current) setLoading(false)
    }
  }

  async function loadAvailableSlots() {
    const requestId = ++availabilityRequestId.current
    if (!selectedDate || !form.service_id || !business) return

    const dateStr = formatLocalBookingDate(selectedDate)
    const service = services.find(s => s.id === form.service_id)

    // Real availability: query existing appointments for this business on the
    // selected date (+ optional staff filter) and mark any slot whose window
    // overlaps an existing appointment as taken. A booker never sees a slot
    // they can't actually have.
    const { start: dayStart, end: dayEnd } = getBusinessDayBounds(selectedDate, business?.timezone)

    // Availability is resolved server-side for this published business.
    // Anonymous clients receive only busy start/end windows, never appointment
    // rows, staff identifiers, business IDs, or customer-linked fields.
    const { data: booked, error: availabilityError } = await supabase.rpc(
      'get_public_booking_availability',
      {
        p_business_slug: business.slug,
        p_day_start: dayStart.toISOString(),
        p_day_end: dayEnd.toISOString(),
        p_staff_id: form.staff_id || null,
      },
    )
    if (requestId !== availabilityRequestId.current) return

    if (availabilityError) {
      setAvailableSlots([])
      setError('We could not check availability right now. Please try again.')
      return
    }

    const overlaps = (slotStart: Date, slotEnd: Date) =>
      (booked || []).some((b: BusyWindow) => {
        if (b.status === 'cancelled') return false
        const bs = new Date(b.start_time)
        const be = new Date(b.end_time)
        return slotStart < be && bs < slotEnd
      })

    const duration = service?.duration_minutes || 60
    const now = new Date()
    const slots: TimeSlot[] = TIME_SLOTS.map(time => {
      const slotStart = getBusinessDateTime(selectedDate, time, business?.timezone)
      if (!slotStart) return { time, available: false }
      const slotEnd = new Date(slotStart.getTime() + duration * 60000)
      return { time, available: slotStart > now && !overlaps(slotStart, slotEnd) }
    })

    setError(null)
    setAvailableSlots(slots)
    setForm(prev => ({ ...prev, date: dateStr, time: '', staff_id: prev.staff_id || '' }))
  }

  async function submitBooking() {
    if (!business || !form.service_id || !form.date || !form.time) {
      setError('Please fill in all required fields')
      return
    }

    setSubmitting(true)
    setError(null)

    try {
      // The write path goes through a SECURITY DEFINER RPC (same pattern as
      // the public signing flow): anonymous bookers have no table privileges
      // on bare-postgres deployments, and the client upsert's RETURNING needs
      // a SELECT policy anon can never hold. The RPC validates the business +
      // service, upserts the client, guards double-booking, and returns the
      // booking reference atomically.
      const appointmentDate = selectedDate
        ? getBusinessDateTime(selectedDate, form.time, business.timezone)
        : null
      if (!appointmentDate) {
        setError('That local time is unavailable. Please choose another time.')
        return
      }

      const { data, error: bookError } = await supabase.rpc('book_appointment_by_slug', {
        p_business_slug: business.slug,
        p_service_id: form.service_id,
        p_name: form.name,
        p_email: form.email,
        p_start_time: appointmentDate.toISOString(),
        p_phone: form.phone || null,
        p_notes: form.notes || null,
        p_staff_id: form.staff_id || null,
      })

      if (bookError) throw bookError
      const row = Array.isArray(data) ? data[0] : data
      if (!row?.booking_reference) throw new Error('Booking failed')

      setBookingRef(row.booking_reference)
      setStep(4) // Success step
    } catch (err) {
      console.error('Error creating booking:', err)
      const msg = err instanceof Error ? err.message : ''
      setError(
        msg.includes('time slot')
          ? 'That time slot has just been taken — please pick another time.'
          : 'Failed to create booking. Please try again.'
      )
    } finally {
      setSubmitting(false)
    }
  }

  // Calendar helpers
  function getDaysInMonth(date: Date) {
    const year = date.getFullYear()
    const month = date.getMonth()
    const firstDay = new Date(year, month, 1)
    const lastDay = new Date(year, month + 1, 0)
    const days: Date[] = []

    // Add padding days from previous month
    const startPadding = firstDay.getDay()
    for (let i = startPadding - 1; i >= 0; i--) {
      days.push(new Date(year, month, -i))
    }

    // Add days of current month
    for (let i = 1; i <= lastDay.getDate(); i++) {
      days.push(new Date(year, month, i))
    }

    // Add padding days for next month
    const endPadding = 42 - days.length
    for (let i = 1; i <= endPadding; i++) {
      days.push(new Date(year, month + 1, i))
    }

    return days
  }

  function isDateSelectable(date: Date): boolean {
    const today = new Date()
    today.setHours(0, 0, 0, 0)
    // Let the business's actual availability determine whether a date can be booked.
    // Do not impose a global weekday-only rule on businesses that operate weekends.
    return date >= today
  }

  function isToday(date: Date): boolean {
    const today = new Date()
    return date.toDateString() === today.toDateString()
  }

  function isSelected(date: Date): boolean {
    return selectedDate?.toDateString() === date.toDateString()
  }

  const days = getDaysInMonth(currentMonth)
  const selectedService = services.find(s => s.id === form.service_id)

  if (loading) {
    return (
      <div className="min-h-screen bg-[var(--av-surface-2)] flex items-center justify-center">
        <Loader2 className="w-8 h-8 animate-spin text-[var(--av-primary)]" />
      </div>
    )
  }

  if (error && !business) {
    return (
      <div className="min-h-screen bg-[var(--av-surface-2)] flex items-center justify-center px-6">
        <div role="alert" className="max-w-md rounded-2xl bg-white p-6 text-center shadow-sm">
          <AlertCircle className="mx-auto h-8 w-8 text-[var(--av-danger)]" aria-hidden="true" />
          <h1 className="mt-3 text-lg font-semibold text-[var(--av-text)]">Booking is unavailable</h1>
          <p className="mt-2 text-sm text-[var(--av-text-muted)]">{error}</p>
        </div>
      </div>
    )
  }

  return (
    <div className="min-h-screen bg-[var(--av-surface-2)]">
      {/* Header */}
      <div className="bg-white border-b border-[var(--av-border)] px-6 py-4">
        <div className="max-w-4xl mx-auto">
          <h1 className="text-xl font-semibold text-[var(--av-text)]">
            {business?.name || 'Book an Appointment'}
          </h1>
          <p className="text-sm text-[var(--av-text-muted)] mt-0.5">Schedule your appointment online</p>
        </div>
      </div>

      {/* Progress Steps */}
      <div className="bg-white border-b border-[var(--av-border)]">
        <div className="max-w-4xl mx-auto px-6 py-4">
          <div className="flex items-center justify-between">
            {[
              { num: 1, label: 'Service' },
              { num: 2, label: 'Date & Time' },
              { num: 3, label: 'Details' },
              { num: 4, label: 'Confirm' },
            ].map((s, i) => (
              <div key={s.num} className="flex items-center">
                <div className={`w-8 h-8 rounded-full flex items-center justify-center text-sm font-medium ${
                  step >= s.num
                    ? 'bg-[var(--av-primary-soft)] text-white'
                    : 'bg-[var(--av-surface-2)] text-[var(--av-text-muted)]'
                }`}>
                  {step > s.num ? <CheckCircle2 className="w-5 h-5" /> : s.num}
                </div>
                <span className={`ml-2 text-sm font-medium ${
                  step >= s.num ? 'text-[var(--av-text)]' : 'text-[var(--av-text-muted)]'
                }`}>
                  {s.label}
                </span>
                {i < 3 && (
                  <div className={`w-12 h-0.5 mx-4 ${
                    step > s.num ? 'bg-[var(--av-primary-soft)]' : 'bg-[var(--av-surface-2)]'
                  }`} />
                )}
              </div>
            ))}
          </div>
        </div>
      </div>

      <div className="max-w-4xl mx-auto px-6 py-8">
        {error && (
          <div className="mb-6 p-4 bg-[var(--av-danger-soft)] border border-[var(--av-danger)]/30 rounded-lg flex items-center gap-3 text-[var(--av-danger)]">
            <AlertCircle className="w-5 h-5 flex-shrink-0" />
            {error}
          </div>
        )}

        {/* Step 1: Service Selection */}
        {step === 1 && (
          <div>
            <h2 className="text-lg font-semibold text-[var(--av-text)] mb-4">Select a Service</h2>
            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {services.map(service => (
                <button
                  type="button"
                  key={service.id}
                  aria-pressed={form.service_id === service.id}
                  onClick={() => setForm(prev => ({ ...prev, service_id: service.id, time: '' }))}
                  className={`w-full text-left p-4 rounded-xl border-2 cursor-pointer transition-all ${
                    form.service_id === service.id
                      ? 'border-[var(--av-border-strong)] bg-[var(--av-primary-soft)]'
                      : 'border-[var(--av-border)] hover:border-[var(--av-border-strong)]'
                  }`}
                >
                  <div className="flex items-start justify-between">
                    <div>
                      <h3 className="font-medium text-[var(--av-text)]">{service.name}</h3>
                      {service.description && (
                        <p className="text-sm text-[var(--av-text-muted)] mt-1">{service.description}</p>
                      )}
                    </div>
                    <div className="text-right">
                      {service.price !== undefined && service.price !== null && (
                        <p className="font-semibold text-[var(--av-text)]">
                          {formatCurrency(service.price)}
                        </p>
                      )}
                      <p className="text-xs text-[var(--av-text-muted)]">
                        {service.duration_minutes} min
                      </p>
                    </div>
                  </div>
                </button>
              ))}
            </div>

            {services.length === 0 && (
              <p role="status" className="mt-4 rounded-xl bg-[var(--av-surface-2)] p-4 text-sm text-[var(--av-text-muted)]">
                No services are available to book yet. Please contact the business directly, or try again later.
              </p>
            )}

            {form.service_id && (
              <div className="mt-6 flex justify-end">
                <button
                  onClick={() => setStep(2)}
                  className="px-6 py-2 bg-[var(--av-primary-soft)] text-white rounded-lg font-medium hover:bg-[var(--av-primary-soft)] flex items-center gap-2"
                >
                  Continue
                  <ChevronRight className="w-4 h-4" />
                </button>
              </div>
            )}
          </div>
        )}

        {/* Step 2: Date & Time Selection */}
        {step === 2 && (
          <div className="grid grid-cols-1 md:grid-cols-2 gap-8">
            {/* Calendar */}
            <div className="bg-white rounded-xl border border-[var(--av-border)] p-6">
              <div className="flex items-center justify-between mb-4">
                <h3 className="font-semibold text-[var(--av-text)]">
                  {formatDate(currentMonth, { month: 'long', year: 'numeric' })}
                </h3>
                <div className="flex gap-2">
                  <button aria-label="Previous month"
                    onClick={() => {
                      const d = new Date(currentMonth)
                      d.setMonth(d.getMonth() - 1)
                      setCurrentMonth(d)
                    }}
                    className="p-2 hover:bg-[var(--av-surface-2)] rounded-lg"
                  >
                    <ChevronLeft className="w-5 h-5" />
                  </button>
                  <button aria-label="Next month"
                    onClick={() => {
                      const d = new Date(currentMonth)
                      d.setMonth(d.getMonth() + 1)
                      setCurrentMonth(d)
                    }}
                    className="p-2 hover:bg-[var(--av-surface-2)] rounded-lg"
                  >
                    <ChevronRight className="w-5 h-5" />
                  </button>
                </div>
              </div>

              <div className="grid grid-cols-7 gap-1 mb-2">
                {['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'].map(day => (
                  <div key={day} className="text-center text-xs font-medium text-[var(--av-text-muted)] py-2">
                    {day}
                  </div>
                ))}
              </div>

              <div className="grid grid-cols-7 gap-1">
                {days.map((date, i) => {
                  const selectable = isDateSelectable(date)
                  const isCurrentMonth = date.getMonth() === currentMonth.getMonth()
                  
                  return (
                    <button
                      key={i}
                      onClick={() => selectable && setSelectedDate(date)}
                      disabled={!selectable}
                      className={`aspect-square flex items-center justify-center rounded-lg text-sm ${
                        !isCurrentMonth
                          ? 'text-gray-300'
                          : !selectable
                          ? 'text-gray-300 cursor-not-allowed'
                          : isSelected(date)
                          ? 'bg-[var(--av-primary-soft)] text-white'
                          : isToday(date)
                          ? 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]'
                          : 'hover:bg-[var(--av-surface-2)]'
                      }`}
                    >
                      {date.getDate()}
                    </button>
                  )
                })}
              </div>
            </div>

            {/* Time Slots */}
            <div className="bg-white rounded-xl border border-[var(--av-border)] p-6">
              <h3 className="font-semibold text-[var(--av-text)] mb-4">
                {selectedDate
                  ? `Available Times - ${formatDate(selectedDate, { weekday: 'long', month: 'long', day: 'numeric' })}`
                  : 'Select a date first'}
              </h3>

              {selectedDate ? (
                <div className="grid grid-cols-3 gap-2">
                  {availableSlots.map(slot => (
                    <button
                      key={slot.time}
                      onClick={() => slot.available && setForm(prev => ({ ...prev, time: slot.time }))}
                      disabled={!slot.available}
                      className={`py-2 px-3 rounded-lg text-sm font-medium ${
                        !slot.available
                          ? 'bg-gray-100 text-[var(--av-text-muted)] cursor-not-allowed line-through'
                          : form.time === slot.time
                          ? 'bg-[var(--av-primary-soft)] text-white'
                          : 'bg-gray-100 hover:bg-[var(--av-surface-2)]'
                      }`}
                    >
                      {slot.time}
                    </button>
                  ))}
                </div>
              ) : (
                <p className="text-[var(--av-text-muted)] text-sm">Please select a date to see available times</p>
              )}

              {form.time && (
                <div className="mt-6 flex justify-end">
                  <button
                    onClick={() => setStep(3)}
                    className="px-6 py-2 bg-[var(--av-primary-soft)] text-white rounded-lg font-medium hover:bg-[var(--av-primary-soft)] flex items-center gap-2"
                  >
                    Continue
                    <ChevronRight className="w-4 h-4" />
                  </button>
                </div>
              )}
            </div>
          </div>
        )}

        {/* Step 3: Contact Details */}
        {step === 3 && (
          <div className="max-w-lg mx-auto">
            <h2 className="text-lg font-semibold text-[var(--av-text)] mb-4">Your Details</h2>

            <div className="bg-white rounded-xl border border-[var(--av-border)] p-6 space-y-4">
              <div>
                <label htmlFor="booking-name" className="block text-sm font-medium text-gray-700 mb-1">Full Name *</label>
                <input
                  id="booking-name"
                  type="text"
                  autoComplete="name"
                  required
                  value={form.name}
                  onChange={(e) => setForm(prev => ({ ...prev, name: e.target.value }))}
                  className="w-full px-4 py-2 border border-[var(--av-border)] rounded-lg focus:outline-none focus:ring-2 focus:ring-blue-500"
                  placeholder="John Doe"
                />
              </div>

              <div>
                <label htmlFor="booking-email" className="block text-sm font-medium text-gray-700 mb-1">Email *</label>
                <input
                  id="booking-email"
                  type="email"
                  autoComplete="email"
                  required
                  value={form.email}
                  onChange={(e) => setForm(prev => ({ ...prev, email: e.target.value }))}
                  className="w-full px-4 py-2 border border-[var(--av-border)] rounded-lg focus:outline-none focus:ring-2 focus:ring-blue-500"
                  placeholder="john@example.com"
                />
              </div>

              <div>
                <label htmlFor="booking-phone" className="block text-sm font-medium text-gray-700 mb-1">Phone *</label>
                <input
                  id="booking-phone"
                  type="tel"
                  autoComplete="tel"
                  required
                  value={form.phone}
                  onChange={(e) => setForm(prev => ({ ...prev, phone: e.target.value }))}
                  className="w-full px-4 py-2 border border-[var(--av-border)] rounded-lg focus:outline-none focus:ring-2 focus:ring-blue-500"
                  placeholder="+234..."
                />
              </div>

              <div>
                <label htmlFor="booking-notes" className="block text-sm font-medium text-gray-700 mb-1">Notes (optional)</label>
                <textarea
                  id="booking-notes"
                  value={form.notes}
                  onChange={(e) => setForm(prev => ({ ...prev, notes: e.target.value }))}
                  rows={3}
                  className="w-full px-4 py-2 border border-[var(--av-border)] rounded-lg focus:outline-none focus:ring-2 focus:ring-blue-500 resize-none"
                  placeholder="Any special requests or notes..."
                />
              </div>
            </div>

            <div className="mt-6 flex justify-between">
              <button
                onClick={() => setStep(2)}
                className="px-6 py-2 border border-[var(--av-border)] rounded-lg font-medium hover:bg-[var(--av-surface-2)] flex items-center gap-2"
              >
                <ChevronLeft className="w-4 h-4" />
                Back
              </button>
              <button
                onClick={submitBooking}
                disabled={submitting || !form.name || !form.email || !form.phone}
                className="px-6 py-2 bg-[var(--av-primary-soft)] text-white rounded-lg font-medium hover:bg-[var(--av-primary-soft)] disabled:opacity-50 flex items-center gap-2"
              >
                {submitting ? (
                  <>
                    <Loader2 className="w-4 h-4 animate-spin" />
                    Booking...
                  </>
                ) : (
                  <>
                    Confirm Booking
                    <CheckCircle2 className="w-4 h-4" />
                  </>
                )}
              </button>
            </div>
          </div>
        )}

        {/* Step 4: Confirmation */}
        {step === 4 && (
          <div className="max-w-lg mx-auto text-center">
            <div className="bg-white rounded-xl border border-[var(--av-border)] p-8">
              <div className="w-16 h-16 bg-green-100 rounded-full flex items-center justify-center mx-auto mb-4">
                <CheckCircle2 className="w-8 h-8 text-[var(--av-success)]" />
              </div>

              <h2 className="text-xl font-semibold text-[var(--av-text)] mb-2">Booking Confirmed!</h2>
              <p className="text-[var(--av-text-muted)] mb-6">
                Your appointment has been scheduled successfully.
              </p>

              <div className="bg-[var(--av-surface-2)] rounded-lg p-4 mb-6">
                <p className="text-sm text-[var(--av-text-muted)]">Booking Reference</p>
                <p className="text-2xl font-bold text-[var(--av-text)]">{bookingRef}</p>
              </div>

              <div className="text-left bg-[var(--av-surface-2)] rounded-lg p-4 space-y-3">
                <div className="flex items-center gap-3">
                  <Calendar className="w-5 h-5 text-[var(--av-text-muted)]" />
                  <div>
                    <p className="text-sm font-medium text-[var(--av-text)]">{selectedService?.name}</p>
                    <p className="text-xs text-[var(--av-text-muted)]">
                      {selectedDate ? formatDate(selectedDate, { year: undefined, weekday: 'long', month: 'long', day: 'numeric' }) : ''} at {form.time}
                    </p>
                  </div>
                </div>
              </div>

              <p className="text-sm text-[var(--av-text-muted)] mt-6">
                Keep this reference for your records. Contact the business directly if you need to change your appointment.
              </p>
            </div>
          </div>
        )}
      </div>
    </div>
  )
}

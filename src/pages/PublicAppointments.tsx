// Staff appointment booking page.
// Customer self-service booking stays disabled until a scoped, abuse-protected public endpoint exists.

import { formatDate, formatCurrency } from '../lib/format'
import { addDaysToDateString, businessDateTimeToUtc, dateStringInTimeZone, localDateString } from '../lib/appointmentTime'
import { useState, useEffect, useCallback } from 'react'
import { useParams, useSearchParams } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useBusiness } from '../lib/BusinessContext'
import {
  Calendar, CheckCircle2,
  AlertCircle, ChevronLeft, ChevronRight, Loader2
} from 'lucide-react'

interface Service {
  id: string
  name: string
  description?: string | null
  duration_minutes: number
  price?: number | null
  color?: string | null
}

interface Staff {
  id: string
  full_name: string | null
  avatar_url?: string | null
  bio?: string | null
}

interface TimeSlot {
  time: string
  available: boolean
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

const PAGE_LOAD_TIME = new Date()

export default function PublicAppointmentsPage() {
  const { slug } = useParams<{ slug?: string }>()
  const [searchParams] = useSearchParams()
  const preselectedServiceId = searchParams.get('service')
  const { activeBusinessId, loading: businessLoading } = useBusiness()

  const [business, setBusiness] = useState<any>(null)
  const [services, setServices] = useState<Service[]>([])
  const [staffMembers, setStaffMembers] = useState<Staff[]>([])
  const [loading, setLoading] = useState(true)
  const [step, setStep] = useState(1)

  // Calendar state
  const [currentMonth, setCurrentMonth] = useState(PAGE_LOAD_TIME)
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

  const loadBusinessData = useCallback(async () => {
    try {
      setLoading(true)
      setError(null)

      if (!activeBusinessId) {
        setBusiness(null)
        setError('Select an active business before creating an appointment.')
        return
      }

      const { data: biz, error: bizError } = await supabase
        .from('businesses')
        .select('id, name, slug, brand_name, base_currency, timezone')
        .eq('id', activeBusinessId)
        .maybeSingle()

      if (bizError || !biz) {
        setBusiness(null)
        setError('Your active business could not be loaded. Please try again.')
        return
      }

      if (slug && biz.slug !== slug) {
        setBusiness(null)
        setError('This booking link does not belong to your active business.')
        return
      }

      if (!biz.slug) {
        setBusiness(null)
        setError('Add a booking slug to this business before creating appointments here.')
        return
      }

      setBusiness(biz)

      const [{ data: servicesData, error: servicesError }, { data: staffData, error: staffError }] = await Promise.all([
        supabase
          .from('services')
          .select('id, name, description, duration_minutes, price, color, is_active')
          .eq('business_id', biz.id)
          .eq('is_active', true)
          .order('name'),
        supabase
          .from('staff')
          .select('id, full_name, avatar_url, bio')
          .eq('business_id', biz.id)
          .eq('is_active', true)
          .order('full_name'),
      ])

      if (servicesError || staffError) {
        setError('Appointment services or staff could not be loaded. Please retry.')
        return
      }

      setServices(servicesData ?? [])
      setStaffMembers(staffData ?? [])

      // Pre-select only a service that belongs to this active business.
      const serviceId = preselectedServiceId
      if (serviceId && (servicesData ?? []).some(service => service.id === serviceId)) {
        setForm(prev => ({ ...prev, service_id: serviceId }))
      }
    } catch (err) {
      console.error('Error loading appointment data:', err)
      setError('Failed to load appointment information')
    } finally {
      setLoading(false)
    }
  }, [activeBusinessId, slug, preselectedServiceId])

  const loadAvailableSlots = useCallback(async () => {
    if (!selectedDate || !form.service_id || !business) return

    const dateStr = [selectedDate.getFullYear(), String(selectedDate.getMonth() + 1).padStart(2, '0'), String(selectedDate.getDate()).padStart(2, '0')].join('-')
    const service = services.find(s => s.id === form.service_id)

    // Real availability: query existing appointments for this business on the
    // selected date (+ optional staff filter) and mark any slot whose window
    // overlaps an existing appointment as taken. A booker never sees a slot
    // they can't actually have.
    const timeZone = business.timezone || 'UTC'
    const dayStart = businessDateTimeToUtc(dateStr, '00:00', timeZone)
    const dayEnd = businessDateTimeToUtc(addDaysToDateString(dateStr, 1), '00:00', timeZone)

    const query = supabase
      .from('appointments')
      .select('start_time, end_time, staff_id, status')
      .eq('business_id', business.id)
      .gte('start_time', dayStart.toISOString())
      .lt('start_time', dayEnd.toISOString())
      .in('status', ['confirmed', 'pending'])

    if (form.staff_id) query.or(`staff_id.is.null,staff_id.eq.${form.staff_id}`)

    const { data: booked } = await query

    const overlaps = (slotStart: Date, slotEnd: Date) =>
      (booked || []).some(b => {
        if (b.status === 'cancelled') return false
        const bs = new Date(b.start_time)
        const be = new Date(b.end_time)
        return slotStart < be && bs < slotEnd
      })

    const duration = service?.duration_minutes || 60
    const endOfBusinessDay = businessDateTimeToUtc(dateStr, '17:00', timeZone)
    const slots: TimeSlot[] = TIME_SLOTS.map(time => {
      const slotStart = businessDateTimeToUtc(dateStr, time, timeZone)
      const slotEnd = new Date(slotStart.getTime() + duration * 60000)
      return { time, available: slotEnd <= endOfBusinessDay && !overlaps(slotStart, slotEnd) }
    })

    setAvailableSlots(slots)
    setForm(prev => ({ ...prev, date: dateStr, time: '', staff_id: prev.staff_id || '' }))
  }, [selectedDate, form.service_id, form.staff_id, business, services])

  useEffect(() => {
    if (!businessLoading) void loadBusinessData()
  }, [businessLoading, loadBusinessData])

  useEffect(() => {
    if (selectedDate) void loadAvailableSlots()
  }, [selectedDate, loadAvailableSlots])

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
      const appointmentDate = businessDateTimeToUtc(form.date, form.time, business.timezone || 'UTC')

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

  const todayKey = dateStringInTimeZone(PAGE_LOAD_TIME, business?.timezone || 'UTC')

  function isDateSelectable(date: Date): boolean {
    const today = todayKey
    const dateKey = localDateString(date)
    const lastBookableDate = addDaysToDateString(today, 90)
    const dayOfWeek = date.getDay()

    if (dateKey < today || dateKey > lastBookableDate) return false
    if (dayOfWeek === 0 || dayOfWeek === 6) return false

    return true
  }

  function isToday(date: Date): boolean {
    return localDateString(date) === todayKey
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
            {business?.brand_name || business?.name || 'Book an Appointment'}
          </h1>
          <p className="text-sm text-[var(--av-text-muted)] mt-0.5">Create an appointment for a customer in your active business</p>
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
                  key={service.id}
                  type="button"
                  aria-pressed={form.service_id === service.id}
                  onClick={() => setForm(prev => ({ ...prev, service_id: service.id, time: '' }))}
                  className={`w-full text-left p-4 rounded-xl border-2 transition-all ${
                    form.service_id === service.id
                      ? 'border-[var(--av-border-strong)] bg-[var(--av-primary-soft)]'
                      : 'border-[var(--av-border)] hover:border-[var(--av-border-strong)]'
                  }`}
                >
                  <div className="flex items-start justify-between">
                    <div>
                      <span className="font-medium text-[var(--av-text)]">{service.name}</span>
                      {service.description && (
                        <p className="text-sm text-[var(--av-text-muted)] mt-1">{service.description}</p>
                      )}
                    </div>
                    <div className="text-right">
                      {service.price != null && (
                        <p className="font-semibold text-[var(--av-text)]">
                          {formatCurrency(service.price, business?.base_currency)}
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

            {form.service_id && staffMembers.length > 0 && (
              <div className="mt-6">
                <label htmlFor="appointment-staff" className="block text-sm font-medium text-[var(--av-text)] mb-2">
                  Team member
                </label>
                <select
                  id="appointment-staff"
                  value={form.staff_id || ''}
                  onChange={event => setForm(prev => ({ ...prev, staff_id: event.target.value, time: '' }))}
                  className="w-full rounded-lg border border-[var(--av-border)] bg-white px-3 py-2 text-sm text-[var(--av-text)]"
                >
                  <option value="">Any available team member</option>
                  {staffMembers.map(member => (
                    <option key={member.id} value={member.id}>{member.full_name || 'Team member'}</option>
                  ))}
                </select>
                <p className="mt-1 text-xs text-[var(--av-text-muted)]">
                  Availability updates when you choose a team member.
                </p>
              </div>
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
                <label className="block text-sm font-medium text-gray-700 mb-1">Full Name *</label>
                <input
                  type="text"
                  value={form.name}
                  onChange={(e) => setForm(prev => ({ ...prev, name: e.target.value }))}
                  className="w-full px-4 py-2 border border-[var(--av-border)] rounded-lg focus:outline-none focus:ring-2 focus:ring-blue-500"
                  placeholder="John Doe"
                />
              </div>

              <div>
                <label className="block text-sm font-medium text-gray-700 mb-1">Email *</label>
                <input
                  type="email"
                  value={form.email}
                  onChange={(e) => setForm(prev => ({ ...prev, email: e.target.value }))}
                  className="w-full px-4 py-2 border border-[var(--av-border)] rounded-lg focus:outline-none focus:ring-2 focus:ring-blue-500"
                  placeholder="john@example.com"
                />
              </div>

              <div>
                <label className="block text-sm font-medium text-gray-700 mb-1">Phone *</label>
                <input
                  type="tel"
                  value={form.phone}
                  onChange={(e) => setForm(prev => ({ ...prev, phone: e.target.value }))}
                  className="w-full px-4 py-2 border border-[var(--av-border)] rounded-lg focus:outline-none focus:ring-2 focus:ring-blue-500"
                  placeholder="+234..."
                />
              </div>

              <div>
                <label className="block text-sm font-medium text-gray-700 mb-1">Notes (optional)</label>
                <textarea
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
                The appointment has been recorded for this business. Follow up with the customer using the contact details provided.
              </p>
            </div>
          </div>
        )}
      </div>
    </div>
  )
}

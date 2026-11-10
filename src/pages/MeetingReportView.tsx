import { formatDateTime, formatDate } from '../lib/format'
import { useState, useEffect, useCallback } from 'react'
import { useParams, useNavigate } from 'react-router-dom'
import { useToast } from '../components/Toast'
import {
  FileText, ArrowLeft, Loader2, Send, Printer,
  Gavel, ListChecks, Calendar, MapPin, Clock, Users, CheckCircle2, Video, ScrollText, UserCheck,
} from 'lucide-react'
import { supabase } from '../lib/supabase'
import {
  fetchMeetingReports, generateMeetingReport,
  type MeetingReport,
} from '../lib/businessOS'

const BRAND = {
  primary: 'var(--av-primary)',
  primarySoft: 'var(--av-primary-soft)',
  surface: 'var(--av-surface-elevated)',
  surface2: 'var(--av-surface-2)',
  text: 'var(--av-text)',
  textSecondary: 'var(--av-text-secondary)',
  textMuted: 'var(--av-text-muted)',
  border: 'var(--av-border)',
  success: 'var(--av-success)',
  danger: 'var(--av-danger)',
  warning: 'var(--av-warning)',
}

export default function MeetingReportView() {
  const { meetingId } = useParams<{ meetingId: string }>()
  const navigate = useNavigate()
  const { showToast } = useToast()

  const [reports, setReports] = useState<MeetingReport[]>([])
  const [loading, setLoading] = useState(true)
  const [generating, setGenerating] = useState(false)
  const [selectedReport, setSelectedReport] = useState<MeetingReport | null>(null)
  const [recordingUrl, setRecordingUrl] = useState<string | null>(null)
  const [transcript, setTranscript] = useState<{full_text:string;language:string;duration_seconds:number|null;created_at:string} | null>(null)
  const [attendance, setAttendance] = useState<any[]>([])

  const load = useCallback(async () => {
    if (!meetingId) return
    setLoading(true)
    const list = await fetchMeetingReports(meetingId)
    setReports(list)
    setSelectedReport(list[0] ?? null)
    const [{data:media},{data:tx},{data:participants}] = await Promise.all([
      supabase.from('meeting_media').select('storage_path,duration_seconds,processing_status,created_at').eq('meeting_id',meetingId).eq('media_type','recording').eq('processing_status','available').is('deleted_at',null).order('created_at',{ascending:false}).limit(1),
      supabase.from('meeting_transcripts').select('full_text,language,duration_seconds,created_at').eq('meeting_id',meetingId).eq('processing_status','completed').order('created_at',{ascending:false}).limit(1).maybeSingle(),
      supabase.from('meeting_participants').select('id,staff_id,guest_token,guest_name,guest_email,status,joined_at,left_at,total_seconds,staff:staff_id(name,full_name,email)').eq('meeting_id',meetingId).order('joined_at',{ascending:true})
    ])
    setTranscript(tx ?? null)
    setAttendance(participants ?? [])
    if(media?.[0]?.storage_path){
      const {data:authorizedPath} = await supabase.rpc('generate_recording_signed_url',{p_storage_path:media[0].storage_path,p_expires_seconds:3600})
      if(authorizedPath){
        const {data:signed}=await supabase.storage.from('meeting-recordings').createSignedUrl(String(authorizedPath),3600)
        setRecordingUrl(signed?.signedUrl ?? null)
      }
    }
    setLoading(false)
  }, [meetingId])

  useEffect(() => { load() }, [load])

  const handleGenerate = async () => {
    if (!meetingId) return
    setGenerating(true)
    const result = await generateMeetingReport(meetingId, true)
    setGenerating(false)
    if (result) {
      showToast(`Report generated${result.notified > 0 ? ` — ${result.notified} attendee${result.notified > 1 ? 's' : ''} notified` : ''}`, 'success')
      await load()
    } else {
      showToast('Failed to generate report. Make sure the meeting has a transcript.', 'error')
    }
  }

  const formatMeetingDate = (dateStr: string) => {
    try {
      return formatDate(new Date(dateStr), { day: 'numeric', month: 'long', year: 'numeric' })
    } catch {
      return dateStr
    }
  }

  const formatMeetingTime = (timeStr: string) => {
    try {
      const [h, m] = timeStr.split(':')
      const hour = parseInt(h, 10)
      const ampm = hour >= 12 ? 'PM' : 'AM'
      const hour12 = hour % 12 || 12
      return `${hour12}:${m} ${ampm}`
    } catch {
      return timeStr
    }
  }

  if (loading) {
    return (
      <div className="min-h-screen flex items-center justify-center" style={{ backgroundColor: BRAND.surface2 }}>
        <Loader2 className="animate-spin" size={32} style={{ color: BRAND.primary }} />
      </div>
    )
  }

  return (
    <div className="min-h-screen" style={{ backgroundColor: BRAND.surface2 }}>
      <div className="max-w-4xl mx-auto p-4 md:p-6">
        {/* Header */}
        <div className="flex items-center gap-3 mb-6 no-print">
          <button
            onClick={() => navigate(`/app/meetings/${meetingId}/intelligence`)}
            className="p-2 rounded-lg"
            style={{ color: BRAND.textSecondary }}
          >
            <ArrowLeft size={20} />
          </button>
          <div className="flex-1">
            <h1 className="text-2xl font-semibold" style={{ color: BRAND.text }}>
              Meeting Report
            </h1>
            <p className="text-sm" style={{ color: BRAND.textSecondary }}>
              A composed snapshot of the meeting intelligence — printable + shareable.
            </p>
          </div>
          <button
            onClick={handleGenerate}
            disabled={generating}
            className="flex items-center gap-2 px-4 py-2.5 rounded-lg text-sm font-medium text-white"
            style={{ backgroundColor: BRAND.primary }}
          >
            {generating ? <Loader2 size={16} className="animate-spin" /> : <Send size={16} />}
            {generating ? 'Generating...' : 'Generate + Notify'}
          </button>
          {selectedReport && (
            <button
              onClick={() => window.print()}
              className="flex items-center gap-2 px-4 py-2.5 rounded-lg text-sm"
              style={{ backgroundColor: BRAND.surface2, color: BRAND.textSecondary }}
            >
              <Printer size={16} /> Print
            </button>
          )}
        </div>

        {/* Report selector */}
        {reports.length > 1 && (
          <div className="mb-4 flex gap-2 overflow-x-auto pb-2 no-print">
            {reports.map(r => (
              <button
                key={r.id}
                onClick={() => setSelectedReport(r)}
                className="flex-shrink-0 px-3 py-2 rounded-lg text-xs"
                style={{
                  backgroundColor: selectedReport?.id === r.id ? BRAND.primarySoft : BRAND.surface,
                  border: `1px solid ${selectedReport?.id === r.id ? BRAND.primary : BRAND.border}`,
                  color: selectedReport?.id === r.id ? BRAND.primary : BRAND.textSecondary,
                }}
              >
                {formatDateTime(new Date(r.created_at))}
              </button>
            ))}
          </div>
        )}

        {/* Report content */}
        {!selectedReport ? (
          <div className="rounded-2xl p-12 text-center" style={{ backgroundColor: BRAND.surface, boxShadow: 'var(--av-design-shadow)', border: '1px solid var(--av-design-line)' }}>
            <FileText size={48} className="mx-auto mb-3" style={{ color: BRAND.textMuted }} />
            <h3 className="text-lg font-semibold mb-1" style={{ color: BRAND.text }}>
              No reports yet
            </h3>
            <p className="text-sm" style={{ color: BRAND.textSecondary }}>
              Generate a report to compose the summary, decisions, and action items into a shareable document.
              Attendees will be notified.
            </p>
          </div>
        ) : (
          <div className="rounded-2xl p-8" style={{ backgroundColor: BRAND.surface, boxShadow: 'var(--av-design-shadow)', border: '1px solid var(--av-design-line)' }}>
            {/* Meeting header */}
            <div className="mb-6 pb-6" style={{ borderBottom: `1px solid ${BRAND.border}` }}>
              <h1 className="text-2xl font-bold mb-3" style={{ color: BRAND.text }}>
                {selectedReport.report_data.meeting.title}
              </h1>
              <div className="flex flex-wrap gap-4 text-sm" style={{ color: BRAND.textSecondary }}>
                <span className="flex items-center gap-1.5">
                  <Calendar size={14} /> {formatMeetingDate(selectedReport.report_data.meeting.date)}
                </span>
                <span className="flex items-center gap-1.5">
                  <Clock size={14} /> {formatMeetingTime(selectedReport.report_data.meeting.start_time)}
                  {selectedReport.report_data.meeting.end_time && ` — ${formatMeetingTime(selectedReport.report_data.meeting.end_time)}`}
                </span>
                {selectedReport.report_data.meeting.location && (
                  <span className="flex items-center gap-1.5">
                    <MapPin size={14} /> {selectedReport.report_data.meeting.location}
                  </span>
                )}
                {selectedReport.report_data.attendees.length > 0 && (
                  <span className="flex items-center gap-1.5">
                    <Users size={14} /> {selectedReport.report_data.attendees.length} attendee{selectedReport.report_data.attendees.length > 1 ? 's' : ''}
                  </span>
                )}
              </div>
            </div>

            {/* Recording + attendance evidence */}
            {(recordingUrl || transcript || attendance.length > 0) && (
              <div className="mb-6 grid gap-4 md:grid-cols-2">
                {recordingUrl && (
                  <div className="rounded-xl border p-4" style={{ borderColor: BRAND.border }}>
                    <h2 className="flex items-center gap-2 text-sm font-semibold mb-3" style={{ color: BRAND.text }}>
                      <Video size={16} style={{ color: BRAND.primary }} /> Meeting recording
                    </h2>
                    <video controls playsInline className="w-full rounded-lg bg-black" src={recordingUrl} />
                  </div>
                )}
                {attendance.length > 0 && (
                  <div className="rounded-xl border p-4" style={{ borderColor: BRAND.border }}>
                    <h2 className="flex items-center gap-2 text-sm font-semibold mb-3" style={{ color: BRAND.text }}>
                      <UserCheck size={16} style={{ color: BRAND.primary }} /> Attendance receipt
                    </h2>
                    <div className="space-y-2">
                      {attendance.map((a:any)=>(
                        <div key={a.id} className="flex items-center justify-between text-xs">
                          <span style={{ color: BRAND.textSecondary }}>
                            {a.staff_id
                              ? (a.staff?.full_name || a.staff?.name || a.staff?.email || 'Staff attendee')
                              : (a.guest_name || a.guest_email || 'Guest attendee')}
                          </span>
                          <span style={{ color: BRAND.textMuted }}>{a.total_seconds ?? 0}s · {a.status}</span>
                        </div>
                      ))}
                    </div>
                  </div>
                )}
              </div>
            )}

            {transcript && (
              <div className="mb-6">
                <h2 className="flex items-center gap-2 text-lg font-semibold mb-3" style={{ color: BRAND.text }}>
                  <ScrollText size={18} style={{ color: BRAND.primary }} /> Transcript
                </h2>
                <div className="rounded-xl p-4 whitespace-pre-wrap text-sm leading-6 max-h-[520px] overflow-y-auto" style={{ backgroundColor: BRAND.surface2, color: BRAND.textSecondary }}>
                  {transcript.full_text}
                </div>
              </div>
            )}

            {/* Summary */}
            {selectedReport.report_data.summary && (
              <div className="mb-6">
                <h2 className="text-lg font-semibold mb-3" style={{ color: BRAND.text }}>
                  Summary
                </h2>
                <div className="text-sm whitespace-pre-wrap" style={{ color: BRAND.textSecondary }}>
                  {selectedReport.report_data.summary}
                </div>
              </div>
            )}

            {/* Key points */}
            {selectedReport.report_data.key_points.length > 0 && (
              <div className="mb-6">
                <h2 className="text-lg font-semibold mb-3" style={{ color: BRAND.text }}>
                  Key Points
                </h2>
                <ul className="space-y-1.5">
                  {selectedReport.report_data.key_points.map((pt, i) => (
                    <li key={i} className="flex items-start gap-2 text-sm" style={{ color: BRAND.textSecondary }}>
                      <CheckCircle2 size={14} className="mt-0.5 flex-shrink-0" style={{ color: BRAND.success }} />
                      {pt}
                    </li>
                  ))}
                </ul>
              </div>
            )}

            {/* Decisions */}
            {selectedReport.report_data.decisions.length > 0 && (
              <div className="mb-6">
                <h2 className="flex items-center gap-2 text-lg font-semibold mb-3" style={{ color: BRAND.text }}>
                  <Gavel size={16} style={{ color: BRAND.primary }} />
                  Decisions ({selectedReport.report_data.decisions.length})
                </h2>
                <div className="space-y-2">
                  {selectedReport.report_data.decisions.map(dec => (
                    <div key={dec.id} className="p-3 rounded-lg" style={{ backgroundColor: BRAND.surface2 }}>
                      <p className="text-sm font-medium" style={{ color: BRAND.text }}>{dec.text}</p>
                      {dec.rationale && (
                        <p className="text-xs mt-1" style={{ color: BRAND.textSecondary }}>{dec.rationale}</p>
                      )}
                    </div>
                  ))}
                </div>
              </div>
            )}

            {/* Actions */}
            {selectedReport.report_data.actions.length > 0 && (
              <div className="mb-6">
                <h2 className="flex items-center gap-2 text-lg font-semibold mb-3" style={{ color: BRAND.text }}>
                  <ListChecks size={16} style={{ color: BRAND.primary }} />
                  Action Items ({selectedReport.report_data.actions.length})
                </h2>
                <div className="space-y-2">
                  {selectedReport.report_data.actions.map(act => (
                    <div key={act.id} className="flex items-start gap-3 p-3 rounded-lg" style={{ backgroundColor: BRAND.surface2 }}>
                      <div
                        className="w-2 h-2 rounded-full mt-1.5 flex-shrink-0"
                        style={{ backgroundColor: act.priority === 'urgent' ? BRAND.danger : act.priority === 'high' ? BRAND.warning : BRAND.primary }}
                      />
                      <div className="flex-1">
                        <p className="text-sm" style={{ color: BRAND.text }}>{act.text}</p>
                        <div className="flex gap-3 mt-1">
                          <span className="text-xs" style={{ color: BRAND.textMuted }}>{act.priority}</span>
                          {act.due_date && (
                            <span className="text-xs" style={{ color: BRAND.textMuted }}>Due: {formatMeetingDate(act.due_date)}</span>
                          )}
                          {act.task_id && (
                            <span className="text-xs" style={{ color: BRAND.success }}>Linked to task</span>
                          )}
                        </div>
                      </div>
                    </div>
                  ))}
                </div>
              </div>
            )}

            {/* Footer */}
            <div className="pt-6 mt-6 text-xs text-center no-print" style={{ borderTop: `1px solid ${BRAND.border}`, color: BRAND.textMuted }}>
              Generated {formatMeetingDate(selectedReport.report_data.generated_at)} at{' '}
              {formatDateTime(new Date(selectedReport.report_data.generated_at))}
              {selectedReport.sent_at && (
                <> · Notified {selectedReport.sent_to.length} attendee{selectedReport.sent_to.length > 1 ? 's' : ''}</>
              )}
            </div>
          </div>
        )}
      </div>
    </div>
  )
}

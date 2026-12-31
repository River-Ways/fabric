import { useParams } from 'react-router-dom'
import Contact from './Contact'

interface LeadCaptureProps {
  source?: string
  onSuccess?: () => void
}

export default function LeadCapture({ source, onSuccess }: LeadCaptureProps) {
  const { source: routeSource } = useParams<{ source?: string }>()
  return <Contact source={source || routeSource || 'website'} onSuccess={onSuccess} />
}

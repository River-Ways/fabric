import { useEffect, useId, useState } from 'react'
import { AvenizeMark } from './AvenizeMark'

/** The canonical Connected-A mark with a restrained, animated liquid edge. */
export default function AvenizeLiquidMark({ size = 28 }: { size?: number }) {
  const filterId = useId().replace(/:/g, '')
  const [reducedMotion, setReducedMotion] = useState(
    () => typeof window !== 'undefined' && window.matchMedia('(prefers-reduced-motion: reduce)').matches,
  )

  useEffect(() => {
    const query = window.matchMedia('(prefers-reduced-motion: reduce)')
    const sync = () => setReducedMotion(query.matches)
    query.addEventListener('change', sync)
    return () => query.removeEventListener('change', sync)
  }, [])

  if (reducedMotion) return <AvenizeMark size={size} variant="mono" />
  return (
    <>
      <svg className="av-liquid-mark-defs" aria-hidden="true" focusable="false">
        <filter id={filterId} x="-18%" y="-18%" width="136%" height="136%">
          <feTurbulence type="fractalNoise" baseFrequency="0.014 0.022" numOctaves="2" seed="7" result="surface">
            <animate attributeName="baseFrequency" values="0.014 0.022;0.019 0.016;0.014 0.022" dur="13s" repeatCount="indefinite" />
          </feTurbulence>
          <feDisplacementMap in="SourceGraphic" in2="surface" scale="1.35" xChannelSelector="R" yChannelSelector="G" />
        </filter>
      </svg>
      <span className="av-liquid-mark" style={{ filter: `url(#${filterId})` }}>
        <AvenizeMark size={size} variant="mono" />
      </span>
    </>
  )
}

import type { SVGProps } from 'react'

interface AvenizeMarkProps extends SVGProps<SVGSVGElement> {
  size?: number
  variant?: 'brand' | 'mono'
}

/**
 * Canonical Avenize Connected-A mark, traced from the approved social identity.
 * Keep the four-piece geometry and negative-space channels unchanged.
 * Brand colour roles are lime (signature), silver (supporting), and gold (premium).
 */
export function AvenizeMark({
  size = 24,
  variant = 'brand',
  className = '',
  ...props
}: AvenizeMarkProps) {
  const mono = variant === 'mono'
  const fills = mono ? ['currentColor','currentColor','currentColor','currentColor'] : [
    'var(--av-mark-lime, #D8F45B)',
    'var(--av-mark-silver, #C4C9CC)',
    'var(--av-mark-lime, #D8F45B)',
    'var(--av-mark-gold, #C6A56A)',
  ]

  return (
    <svg
      xmlns="http://www.w3.org/2000/svg"
      viewBox="200 190 850 850"
      width={size}
      height={size}
      fill="none"
      role={props['aria-label'] ? 'img' : undefined}
      aria-hidden={props['aria-label'] ? undefined : true}
      className={`avenize-brand-mark ${className}`.trim()}
      {...props}
    >
      {props['aria-label'] ? <title>{props['aria-label']}</title> : null}
      <path d="M 543,225 L 612,296 L 923,639 L 942,651 L 957,655 L 1018,655 L 1018,452 L 1014,436 L 1007,422 L 998,410 L 829,234 L 814,224 L 798,219 L 554,219 Z" fill={fills[0]} />
      <path d="M 604,304 L 521,219 L 504,222 L 486,230 L 473,239 L 251,461 L 240,479 L 235,496 L 235,542 L 247,531 L 259,524 L 286,517 L 544,517 L 563,513 L 578,506 L 588,499 L 601,484 L 609,468 L 613,449 L 613,331 L 610,316 Z" fill={fills[1]} />
      <path d="M 253,551 L 240,565 L 235,579 L 235,717 L 239,733 L 247,749 L 263,768 L 484,998 L 498,1008 L 517,1016 L 532,1019 L 554,1019 L 553,721 L 549,705 L 541,689 L 534,679 L 434,571 L 419,558 L 406,551 L 394,547 L 371,544 L 274,544 L 264,546 Z" fill={fills[2]} />
      <path d="M 597,556 L 588,573 L 585,586 L 585,686 L 590,705 L 602,726 L 751,881 L 770,892 L 793,897 L 956,897 L 972,894 L 986,888 L 995,882 L 1007,870 L 1016,855 L 1022,833 L 1020,806 L 1009,782 L 809,559 L 795,546 L 776,535 L 751,529 L 645,529 L 631,532 L 614,540 Z" fill={fills[3]} />
    </svg>
  )
}

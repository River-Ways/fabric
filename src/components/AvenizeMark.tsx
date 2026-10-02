import type { SVGProps } from "react";

interface AvenizeMarkProps extends SVGProps<SVGSVGElement> {
  size?: number;
}

/**
 * Canonical Avenize mark v4.
 * A faceted, directional symbol for connection, continuity and forward movement.
 * It is intentionally monochrome and inherits currentColor.
 */
export function AvenizeMark({ size = 24, className = "", ...props }: AvenizeMarkProps) {
  return (
    <svg
      xmlns="http://www.w3.org/2000/svg"
      viewBox="0 0 64 64"
      width={size}
      height={size}
      fill="none"
      aria-hidden={props['aria-label'] ? undefined : true}
      className={`avenize-brand-mark ${className}`.trim()}
      {...props}
    >
      <path d="M12 18 32 8l20 10-8 5-12-6-12 6-8-5Z" fill="currentColor" />
      <path d="m12 18 8 5v18l12 7 12-7V23l8-5v22L32 56 12 40V18Z" fill="currentColor" opacity=".72" />
      <path d="m20 23 12 6 12-6v12l-12 7-12-7V23Z" fill="currentColor" />
    </svg>
  );
}

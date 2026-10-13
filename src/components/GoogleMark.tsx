/** Official four-colour Google "G" mark for Google OAuth actions.
 * Brand colours are defined once as --av-google-* tokens so this component
 * resolves them like every other surface. */
export default function GoogleMark({ size = 20 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 48 48" aria-hidden="true" focusable="false">
      <path fill="var(--av-google-blue)" d="M43.6 24.5c0-1.4-.1-2.8-.4-4.1H24v7.8h11c-.5 2.5-1.9 4.6-4 6v5h6.5c3.8-3.5 6.1-8.6 6.1-14.7z" />
      <path fill="var(--av-google-green)" d="M24 44c5.5 0 10.1-1.8 13.5-4.8l-6.5-5c-1.8 1.2-4 2-7 2-5.3 0-9.8-3.6-11.4-8.4H5.9v5.2C9.3 39.5 16.1 44 24 44z" />
      <path fill="var(--av-google-yellow)" d="M12.6 27.8a12 12 0 010-7.6V15H5.9a20 20 0 000 18z" />
      <path fill="var(--av-google-red)" d="M24 12.2c3 0 5.7 1 7.8 3.1l5.8-5.8C34.1 6.2 29.5 4 24 4 16.1 4 9.3 8.5 5.9 15l6.7 5.2c1.6-4.8 6.1-8 11.4-8z" />
    </svg>
  )
}

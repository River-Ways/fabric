import React, { forwardRef, useEffect, useRef } from 'react';

export type AvenizeCardVariant = 'flat' | 'elevated' | 'featured' | 'interactive';

export interface AvenizeCardProps extends React.HTMLAttributes<HTMLDivElement> {
  variant?: AvenizeCardVariant;
  selected?: boolean;
  disabled?: boolean;
  interactive?: boolean;
}

export const AvenizeCard = forwardRef<HTMLDivElement, AvenizeCardProps>(
  ({ variant = 'flat', selected = false, disabled = false, interactive = false, className = '', onClick, onKeyDown, role, tabIndex, ...props }, ref) => {
    const isInteractive = interactive || Boolean(onClick);
    const classes = ['av-card-base', className].filter(Boolean).join(' ');

    return (
      <div
        {...props}
        ref={ref}
        className={classes}
        data-variant={isInteractive ? 'interactive' : variant}
        data-selected={selected}
        data-disabled={disabled}
        role={isInteractive ? role ?? 'button' : role}
        tabIndex={isInteractive && !disabled ? tabIndex ?? 0 : tabIndex}
        onClick={disabled ? undefined : onClick}
        onKeyDown={(event) => {
          onKeyDown?.(event);
          if (disabled || !onClick || event.defaultPrevented) return;
          if (event.key === 'Enter' || event.key === ' ') {
            event.preventDefault();
            event.currentTarget.click();
          }
        }}
      />
    );
  },
);
AvenizeCard.displayName = 'AvenizeCard';

export const AvenizeCardHeader = ({ className = '', ...props }: React.HTMLAttributes<HTMLDivElement>) => (
  <div {...props} className={['av-card-header', className].filter(Boolean).join(' ')} />
);
AvenizeCardHeader.displayName = 'AvenizeCardHeader';

export const AvenizeCardContent = ({ className = '', ...props }: React.HTMLAttributes<HTMLDivElement>) => (
  <div {...props} className={['av-card-content', className].filter(Boolean).join(' ')} />
);
AvenizeCardContent.displayName = 'AvenizeCardContent';

export const AvenizeCardFooter = ({ className = '', ...props }: React.HTMLAttributes<HTMLDivElement>) => (
  <div {...props} className={['av-card-footer', className].filter(Boolean).join(' ')} />
);
AvenizeCardFooter.displayName = 'AvenizeCardFooter';

export type AvenizeOverlayKind = 'popover' | 'menu' | 'panel' | 'sheet' | 'modal';
export type AvenizeOverlaySide = 'center' | 'right' | 'left' | 'bottom';

export interface AvenizeOverlayProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  children: React.ReactNode;
  kind?: AvenizeOverlayKind;
  side?: AvenizeOverlaySide;
  ariaLabel?: string;
  closeOnEscape?: boolean;
  closeOnScrim?: boolean;
  className?: string;
  anchored?: boolean;
}

export const AvenizeOverlay = ({
  open,
  onOpenChange,
  children,
  kind = 'modal',
  side = kind === 'modal' ? 'center' : 'right',
  ariaLabel,
  closeOnEscape = true,
  closeOnScrim = true,
  className = '',
  anchored = false,
}: AvenizeOverlayProps) => {
  const panelRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!open) return;
    const previousOverflow = document.body.style.overflow;
    if (!anchored) document.body.style.overflow = 'hidden';

    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape' && closeOnEscape) onOpenChange(false);
    };
    document.addEventListener('keydown', handleKeyDown);
    const timer = window.setTimeout(() => panelRef.current?.focus(), 0);

    return () => {
      window.clearTimeout(timer);
      document.removeEventListener('keydown', handleKeyDown);
      if (!anchored) document.body.style.overflow = previousOverflow;
    };
  }, [open, closeOnEscape, onOpenChange, anchored]);

  if (!open) return null;

  const isModalLike = !anchored && (kind === 'sheet' || kind === 'modal');

  return (
    <>
      {isModalLike && (
        <div
          className="av-overlay-scrim"
          aria-hidden="true"
          onMouseDown={() => closeOnScrim && onOpenChange(false)}
        />
      )}
      <div
        ref={panelRef}
        className={['av-overlay-panel', className].filter(Boolean).join(' ')}
        data-kind={kind}
        data-side={side}
        data-anchored={anchored || undefined}
        role={kind === 'menu' ? 'menu' : 'dialog'}
        aria-modal={isModalLike || undefined}
        aria-label={ariaLabel}
        tabIndex={-1}
        onMouseDown={(event) => event.stopPropagation()}
      >
        {children}
      </div>
    </>
  );
};
AvenizeOverlay.displayName = 'AvenizeOverlay';

export interface AvenizeTaskbarItem {
  id: string;
  label: string;
  icon?: React.ReactNode;
  shortcut?: string;
  active?: boolean;
  disabled?: boolean;
  onClick?: () => void;
}

export interface AvenizeTaskbarProps extends React.HTMLAttributes<HTMLElement> {
  items: AvenizeTaskbarItem[];
  position?: 'bottom' | 'top' | 'inline';
  state?: 'resting' | 'contextual' | 'focus' | 'command';
}

export const AvenizeTaskbar = forwardRef<HTMLElement, AvenizeTaskbarProps>(
  ({ items, position = 'bottom', state = 'resting', className = '', ...props }, ref) => (
    <nav
      {...props}
      ref={ref}
      className={['av-taskbar', className].filter(Boolean).join(' ')}
      data-position={position}
      data-state={state}
      aria-label="Avenize actions"
    >
      {items.map((item) => (
        <button
          key={item.id}
          type="button"
          className="av-taskbar-item"
          data-active={item.active ?? false}
          disabled={item.disabled}
          aria-current={item.active ? 'page' : undefined}
          title={item.shortcut ? `${item.label} (${item.shortcut})` : item.label}
          onClick={item.onClick}
        >
          {item.icon}
          <span>{item.label}</span>
          {item.shortcut && <kbd aria-hidden="true">{item.shortcut}</kbd>}
        </button>
      ))}
    </nav>
  ),
);
AvenizeTaskbar.displayName = 'AvenizeTaskbar';

export const AvenizeMotion = {
  durations: {
    instant: 'var(--av-motion-instant)',
    fast: 'var(--av-motion-fast)',
    normal: 'var(--av-motion-normal)',
    structural: 'var(--av-motion-structural)',
    emphasis: 'var(--av-motion-emphasis)',
  },
  easing: {
    standard: 'var(--av-ease-standard)',
    enter: 'var(--av-ease-enter)',
    exit: 'var(--av-ease-exit)',
  },
} as const;

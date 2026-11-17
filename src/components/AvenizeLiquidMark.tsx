const SVG_NS = 'http://www.w3.org/2000/svg'
let liquidMarkSequence = 0

function svgElement<K extends keyof SVGElementTagNameMap>(
  tag: K,
  attributes: Record<string, string> = {},
): SVGElementTagNameMap[K] {
  const element = document.createElementNS(SVG_NS, tag)
  for (const [name, value] of Object.entries(attributes)) element.setAttribute(name, value)
  return element
}

/** Mounts the canonical three-plane Avenize mark with restrained, accessible liquid refraction. */
export function mountAvenizeLiquidMark(target: HTMLElement, size = 24): () => void {
  const id = `avenize-liquid-mark-${++liquidMarkSequence}`
  const motion = window.matchMedia('(prefers-reduced-motion: reduce)')
  const wrapper = document.createElement('span')
  wrapper.className = 'av-liquid-mark'
  wrapper.setAttribute('aria-hidden', 'true')

  const svg = svgElement('svg', {
    xmlns: SVG_NS,
    viewBox: '0 0 64 64',
    width: String(size),
    height: String(size),
    fill: 'none',
    class: 'avenize-brand-mark',
    'aria-hidden': 'true',
    focusable: 'false',
  })

  const defs = svgElement('defs')
  const filter = svgElement('filter', {
    id,
    x: '-10%',
    y: '-10%',
    width: '120%',
    height: '120%',
    'color-interpolation-filters': 'sRGB',
  })
  const turbulence = svgElement('feTurbulence', {
    type: 'fractalNoise',
    baseFrequency: '0.012 0.028',
    numOctaves: '2',
    seed: '5',
    result: 'distortion',
  })
  const displacement = svgElement('feDisplacementMap', {
    in: 'SourceGraphic',
    in2: 'distortion',
    scale: '1.8',
    xChannelSelector: 'R',
    yChannelSelector: 'G',
  })
  const animate = svgElement('animate', {
    attributeName: 'baseFrequency',
    dur: '14s',
    values: '0.012 0.028;0.018 0.036;0.012 0.028',
    repeatCount: 'indefinite',
  })
  turbulence.append(animate)
  filter.append(turbulence, displacement)
  defs.append(filter)
  svg.append(defs)

  const planes = [
    'M7 18 32 4l25 14v7L32 11 7 25v-7Z',
    'M7 29 32 15l25 14v7L32 22 7 36v-7Z',
    'M7 40 32 26l25 14v7L32 61 7 47v-7Z',
  ]
  planes.forEach((path) => {
    const shape = svgElement('path', { d: path, fill: 'currentColor' })
    svg.append(shape)
  })

  const syncMotion = () => {
    svg.style.filter = motion.matches ? 'none' : `url(#${id})`
    if (motion.matches) animate.remove()
    else if (!animate.parentNode) turbulence.append(animate)
  }
  syncMotion()
  motion.addEventListener('change', syncMotion)

  wrapper.append(svg)
  target.replaceChildren(wrapper)

  return () => {
    motion.removeEventListener('change', syncMotion)
    wrapper.remove()
  }
}

const vertexShader = `
attribute vec2 a_position;
varying vec2 v_uv;
void main() {
  v_uv = a_position * 0.5 + 0.5;
  gl_Position = vec4(a_position, 0.0, 1.0);
}`

const fragmentShader = `
precision highp float;
uniform vec2 u_resolution;
uniform vec2 u_pointer;
uniform float u_time;
varying vec2 v_uv;

float field(vec2 p, float t) {
  vec2 drift = vec2(
    sin(p.y * 2.1 + t * 0.17) * 0.12,
    cos(p.x * 1.8 - t * 0.13) * 0.10
  );
  p += drift;
  float a = length(p - vec2(-0.34, 0.12 + sin(t * 0.12) * 0.035));
  float b = length(p - vec2(0.25, -0.10 + cos(t * 0.10) * 0.04));
  float c = length(p - vec2(0.02, 0.34));
  return 0.46 / (a + 0.08) + 0.34 / (b + 0.10) + 0.18 / (c + 0.12);
}

void main() {
  vec2 uv = v_uv;
  vec2 p = (uv - 0.5) * vec2(u_resolution.x / max(u_resolution.y, 1.0), 1.0);
  vec2 pointer = (u_pointer - 0.5) * vec2(u_resolution.x / max(u_resolution.y, 1.0), 1.0);
  float t = u_time * 0.22;
  float influence = exp(-length(p - pointer) * 1.8);
  p += (pointer - p) * influence * 0.075;
  float energy = field(p, t);
  float contour = smoothstep(1.35, 2.5, energy);
  float edge = smoothstep(1.05, 1.45, energy) - smoothstep(2.25, 2.8, energy);
  vec3 obsidian = vec3(0.055, 0.075, 0.073);
  vec3 moss = vec3(0.23, 0.31, 0.20);
  vec3 lime = vec3(0.78, 0.94, 0.42);
  vec3 warm = vec3(0.78, 0.67, 0.48);
  vec3 color = mix(obsidian, moss, contour * 0.82);
  color = mix(color, lime, edge * 0.52);
  color = mix(color, warm, smoothstep(2.55, 3.15, energy) * 0.20);
  float vignette = 1.0 - smoothstep(0.18, 0.95, length((uv - 0.5) * vec2(1.05, 1.0)));
  float alpha = (0.18 + contour * 0.38 + edge * 0.12) * vignette;
  gl_FragColor = vec4(color, alpha);
}`

function compileShader(gl: WebGLRenderingContext, type: number, source: string) {
  const shader = gl.createShader(type)
  if (!shader) return null
  gl.shaderSource(shader, source)
  gl.compileShader(shader)
  if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) {
    gl.deleteShader(shader)
    return null
  }
  return shader
}

/** Mounts the GPU atmosphere without pulling React into the initial marketing payload. */
export function mountAvenizeShaderField(target: HTMLElement): () => void {
  const canvas = document.createElement('canvas')
  canvas.className = 'av-shader-field'
  canvas.setAttribute('aria-hidden', 'true')
  canvas.dataset.testid = 'avenize-shader-field'
  target.replaceChildren(canvas)

  const gl = canvas.getContext('webgl', {
    alpha: true,
    antialias: false,
    powerPreference: 'low-power',
  })
  if (!gl) {
    canvas.dataset.shaderFallback = 'true'
    return () => canvas.remove()
  }

  const vertex = compileShader(gl, gl.VERTEX_SHADER, vertexShader)
  const fragment = compileShader(gl, gl.FRAGMENT_SHADER, fragmentShader)
  if (!vertex || !fragment) {
    if (vertex) gl.deleteShader(vertex)
    if (fragment) gl.deleteShader(fragment)
    canvas.dataset.shaderFallback = 'true'
    return () => canvas.remove()
  }

  const program = gl.createProgram()
  if (!program) {
    gl.deleteShader(vertex)
    gl.deleteShader(fragment)
    return () => canvas.remove()
  }

  gl.attachShader(program, vertex)
  gl.attachShader(program, fragment)
  gl.linkProgram(program)
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) {
    gl.deleteProgram(program)
    gl.deleteShader(vertex)
    gl.deleteShader(fragment)
    canvas.dataset.shaderFallback = 'true'
    return () => canvas.remove()
  }

  const buffer = gl.createBuffer()
  const position = gl.getAttribLocation(program, 'a_position')
  const resolution = gl.getUniformLocation(program, 'u_resolution')
  const pointer = gl.getUniformLocation(program, 'u_pointer')
  const time = gl.getUniformLocation(program, 'u_time')
  if (!buffer || position < 0 || !resolution || !pointer || !time) {
    if (buffer) gl.deleteBuffer(buffer)
    gl.deleteProgram(program)
    gl.deleteShader(vertex)
    gl.deleteShader(fragment)
    canvas.dataset.shaderFallback = 'true'
    return () => canvas.remove()
  }

  gl.bindBuffer(gl.ARRAY_BUFFER, buffer)
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW)
  gl.useProgram(program)
  gl.enableVertexAttribArray(position)
  gl.vertexAttribPointer(position, 2, gl.FLOAT, false, 0, 0)
  gl.enable(gl.BLEND)
  gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA)

  const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)')
  const point = { x: 0.72, y: 0.48 }
  let frame = 0
  let elapsed = 0
  let visible = true
  let disposed = false

  const resize = () => {
    const ratio = Math.min(window.devicePixelRatio || 1, 1.5)
    const width = Math.max(1, Math.floor(canvas.clientWidth * ratio))
    const height = Math.max(1, Math.floor(canvas.clientHeight * ratio))
    if (canvas.width !== width || canvas.height !== height) {
      canvas.width = width
      canvas.height = height
      gl.viewport(0, 0, width, height)
    }
    gl.uniform2f(resolution, width, height)
  }

  const draw = (now: number) => {
    if (disposed || !visible) return
    if (!reducedMotion.matches) elapsed = now * 0.001
    gl.uniform2f(pointer, point.x, point.y)
    gl.uniform1f(time, elapsed)
    gl.drawArrays(gl.TRIANGLES, 0, 3)
    if (!reducedMotion.matches) frame = window.requestAnimationFrame(draw)
  }

  const onPointerMove = (event: PointerEvent) => {
    const rect = canvas.getBoundingClientRect()
    if (
      event.clientX < rect.left ||
      event.clientX > rect.right ||
      event.clientY < rect.top ||
      event.clientY > rect.bottom
    ) return
    point.x = Math.min(1, Math.max(0, (event.clientX - rect.left) / rect.width))
    point.y = 1 - Math.min(1, Math.max(0, (event.clientY - rect.top) / rect.height))
  }
  const onMotionChange = () => {
    window.cancelAnimationFrame(frame)
    frame = window.requestAnimationFrame(draw)
  }
  const onVisibility = () => {
    visible = document.visibilityState === 'visible'
    if (visible) frame = window.requestAnimationFrame(draw)
    else window.cancelAnimationFrame(frame)
  }

  const resizeObserver = 'ResizeObserver' in window ? new ResizeObserver(resize) : null
  if (resizeObserver) resizeObserver.observe(canvas)
  else window.addEventListener('resize', resize, { passive: true })
  const intersection = 'IntersectionObserver' in window
    ? new IntersectionObserver(([entry]) => {
        visible = entry.isIntersecting && document.visibilityState === 'visible'
        if (visible) frame = window.requestAnimationFrame(draw)
        else window.cancelAnimationFrame(frame)
      })
    : null
  intersection?.observe(canvas)
  window.addEventListener('pointermove', onPointerMove, { passive: true })
  reducedMotion.addEventListener('change', onMotionChange)
  document.addEventListener('visibilitychange', onVisibility)

  resize()
  frame = window.requestAnimationFrame(draw)

  return () => {
    disposed = true
    window.cancelAnimationFrame(frame)
    resizeObserver?.disconnect()
    if (!resizeObserver) window.removeEventListener('resize', resize)
    intersection?.disconnect()
    window.removeEventListener('pointermove', onPointerMove)
    reducedMotion.removeEventListener('change', onMotionChange)
    document.removeEventListener('visibilitychange', onVisibility)
    gl.deleteBuffer(buffer)
    gl.deleteProgram(program)
    gl.deleteShader(vertex)
    gl.deleteShader(fragment)
    canvas.remove()
  }
}

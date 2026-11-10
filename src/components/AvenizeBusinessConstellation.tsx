import { Component, useEffect, useState, type ReactNode } from 'react'
import { Canvas } from '@react-three/fiber'

const NODES = [
  { key: 'customer', position: [-2.25, 1.12, 0] as [number, number, number], color: '#b5cdb2' },
  { key: 'work', position: [2.25, 1.12, 0] as [number, number, number], color: '#b9c8d5' },
  { key: 'people', position: [-2.25, -1.12, 0] as [number, number, number], color: '#d1c3a2' },
  { key: 'money', position: [2.25, -1.12, 0] as [number, number, number], color: '#d7fb69' },
] as const

const CONNECTIONS = new Float32Array([
  0, 0, 0, -2.25, 1.12, 0,
  0, 0, 0, 2.25, 1.12, 0,
  0, 0, 0, -2.25, -1.12, 0,
  0, 0, 0, 2.25, -1.12, 0,
])

function BusinessScene({ selected }: { selected: string }) {
  return (
    <>
      <ambientLight intensity={1.05} />
      <pointLight position={[0, 1.5, 5]} intensity={1.35} color="#ffffff" />
      <lineSegments>
        <bufferGeometry>
          <bufferAttribute attach="attributes-position" args={[CONNECTIONS, 3]} />
        </bufferGeometry>
        <lineBasicMaterial color="#9cac8e" transparent opacity={0.42} />
      </lineSegments>

      <mesh rotation={[0.22, 0.38, 0.12]}>
        <torusGeometry args={[0.78, 0.009, 8, 72]} />
        <meshBasicMaterial color="#8da27c" transparent opacity={0.42} />
      </mesh>
      <mesh rotation={[0.82, -0.28, 0.5]}>
        <torusGeometry args={[1.02, 0.005, 6, 72]} />
        <meshBasicMaterial color="#b8c6a7" transparent opacity={0.24} />
      </mesh>
      <mesh>
        <sphereGeometry args={[0.39, 32, 32]} />
        <meshPhysicalMaterial
          color="#d7fb69"
          emissive="#718d32"
          emissiveIntensity={0.14}
          roughness={0.2}
          metalness={0.22}
          clearcoat={1}
          clearcoatRoughness={0.18}
        />
      </mesh>

      {NODES.map((node) => {
        const active = selected === node.key
        return (
          <group key={node.key} position={node.position} scale={active ? 1.22 : 1}>
            <mesh>
              <sphereGeometry args={[0.23, 24, 24]} />
              <meshBasicMaterial color={node.color} transparent opacity={active ? 0.22 : 0.1} />
            </mesh>
            <mesh>
              <sphereGeometry args={[0.145, 28, 28]} />
              <meshStandardMaterial
                color={node.color}
                emissive={active ? node.color : '#000000'}
                emissiveIntensity={active ? 0.18 : 0}
                roughness={0.28}
                metalness={0.18}
              />
            </mesh>
          </group>
        )
      })}
    </>
  )
}

class WebGLErrorBoundary extends Component<{ children: ReactNode }, { failed: boolean }> {
  state = { failed: false }

  static getDerivedStateFromError() {
    return { failed: true }
  }

  render() {
    return this.state.failed ? null : this.props.children
  }
}

export default function AvenizeBusinessConstellation() {
  const [selected, setSelected] = useState('customer')
  const [supported, setSupported] = useState(false)
  const [reducedMotion, setReducedMotion] = useState(false)

  useEffect(() => {
    const motion = window.matchMedia('(prefers-reduced-motion: reduce)')
    const syncMotion = () => setReducedMotion(motion.matches)
    syncMotion()
    motion.addEventListener?.('change', syncMotion)

    const probe = document.createElement('canvas')
    const context = probe.getContext('webgl2') || probe.getContext('webgl')
    if (context) {
      context.getExtension('WEBGL_lose_context')?.loseContext()
      setSupported(true)
    }

    return () => motion.removeEventListener?.('change', syncMotion)
  }, [])

  useEffect(() => {
    const onSelect = (event: Event) => {
      const key = (event as CustomEvent<string>).detail
      if (NODES.some((node) => node.key === key)) setSelected(key)
    }
    window.addEventListener('avenize:map-select', onSelect)
    return () => window.removeEventListener('avenize:map-select', onSelect)
  }, [])

  if (!supported || reducedMotion) return null

  return (
    <div className="av-3d-canvas" data-avenize-3d="true" aria-hidden="true">
      <WebGLErrorBoundary>
        <Canvas
          aria-hidden="true"
          dpr={[1, 1.2]}
          camera={{ position: [0, 0, 7.2], fov: 40 }}
          gl={{ alpha: true, antialias: false, powerPreference: 'low-power' }}
          frameloop="demand"
          onCreated={({ gl }) => gl.setClearColor(0x000000, 0)}
        >
          <BusinessScene selected={selected} />
        </Canvas>
      </WebGLErrorBoundary>
    </div>
  )
}

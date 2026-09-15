import 'react'

declare module 'react' {
  interface KeyboardEvent<T = Element> {
    isComposing: boolean
  }
}

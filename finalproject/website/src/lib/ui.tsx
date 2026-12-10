import { createContext, useContext } from 'react'
import type { Job } from './store'

export type Toast = { id: number; text: string; tone: 'ok' | 'error' | 'info' }
export type UI = {
  openAuth: (tab?: 'login' | 'register', then?: Job) => void
  openApply: (job: Job) => void
  toast: (text: string, tone?: Toast['tone']) => void
}
export const UICtx = createContext<UI | null>(null)
export const useUI = () => useContext(UICtx)!

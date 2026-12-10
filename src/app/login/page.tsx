'use client'

import { useState } from 'react'
import { supabase } from '@/lib/supabase'
import { Card, CardContent, CardHeader, CardTitle, CardDescription } from '@/components/ui/card'
import { Input } from '@/components/ui/input'
import { Button } from '@/components/ui/button'
import { Label } from '@/components/ui/label'

export default function LoginPage() {
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState('')
  const [loading, setLoading] = useState(false)

  async function handleLogin(e: React.FormEvent) {
    e.preventDefault()
    setError('')
    setLoading(true)

    const { error } = await supabase.auth.signInWithPassword({ email, password })

    setLoading(false)

    if (error) {
      // Tai khoan bi Admin vo hieu hoa -> Supabase Auth tra loi user_banned
      const banned = error.code === 'user_banned' || /banned/i.test(error.message)
      setError(banned ? 'Tài khoản đã bị vô hiệu hóa. Vui lòng liên hệ quản trị viên.' : 'Sai email hoặc mật khẩu')
      return
    }
    window.location.href = '/dashboard'
  }

  return (
    <div className="relative flex min-h-screen items-center justify-center overflow-hidden bg-[#0B2545] p-4">
      {/* Nen: chuyen mau xanh dam -> xanh chu dao, them luoi diem nut mang mo de gop y "ha tang mang" */}
      <div aria-hidden className="pointer-events-none absolute inset-0 bg-[radial-gradient(ellipse_at_top_left,#1F7FD6_0%,#005BAA_35%,#0B2545_75%)]" />
      <div
        aria-hidden
        className="pointer-events-none absolute inset-0 opacity-[0.18]"
        style={{
          backgroundImage: 'radial-gradient(circle, #ffffff 1.2px, transparent 1.6px)',
          backgroundSize: '28px 28px',
          maskImage: 'linear-gradient(to bottom, black 0%, transparent 85%)',
          WebkitMaskImage: 'linear-gradient(to bottom, black 0%, transparent 85%)',
        }}
      />
      <svg aria-hidden className="pointer-events-none absolute inset-0 h-full w-full opacity-25" preserveAspectRatio="xMidYMid slice" viewBox="0 0 1200 800">
        <g stroke="#7CC6F2" strokeWidth="1" fill="none">
          <path d="M80 620 L260 520 L420 600 L560 470 L740 540 L900 420 L1120 500" />
          <path d="M140 180 L300 260 L470 170 L640 240 L820 150 L1000 230 L1150 160" />
          <path d="M260 520 L300 260 M560 470 L640 240 M900 420 L820 150 M740 540 L1000 230" />
        </g>
        <g fill="#BFE3FA">
          {[[80,620],[260,520],[420,600],[560,470],[740,540],[900,420],[1120,500],[140,180],[300,260],[470,170],[640,240],[820,150],[1000,230],[1150,160]].map(([x, y]) => (
            <circle key={`${x}-${y}`} cx={x} cy={y} r="4" />
          ))}
        </g>
      </svg>
      <div aria-hidden className="pointer-events-none absolute -bottom-40 -right-40 h-[28rem] w-[28rem] rounded-full bg-[#1AA3E8] opacity-20 blur-3xl" />

      <Card className="relative w-full max-w-sm shadow-2xl ring-1 ring-white/20">
        <CardHeader className="items-center text-center">
          <CardTitle className="text-h2">Đăng nhập</CardTitle>
          <CardDescription>Hệ thống Quản lý Sự cố ATTT</CardDescription>
        </CardHeader>
        <CardContent>
          <form onSubmit={handleLogin} className="flex flex-col gap-4">
            <div className="flex flex-col gap-2">
              <Label htmlFor="email">Email</Label>
              <Input
                id="email"
                type="email"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                required
              />
            </div>
            <div className="flex flex-col gap-2">
              <Label htmlFor="password">Mật khẩu</Label>
              <Input
                id="password"
                type="password"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                required
              />
            </div>
            {error && <p className="text-sm text-destructive">{error}</p>}
            <Button type="submit" disabled={loading} className="mt-2">
              {loading ? 'Đang đăng nhập...' : 'Đăng nhập'}
            </Button>
          </form>
        </CardContent>
      </Card>
    </div>
  )
}
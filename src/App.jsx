import { useEffect } from 'react'
import { Routes, Route } from 'react-router-dom'
import { supabase, supabaseConfig } from './supabaseClient.js'
import LandingPage from './pages/LandingPage.jsx'
import CustomerPortal from './pages/CustomerPortal.jsx'
import CounterDashboard from './pages/CounterDashboard.jsx'
import RiderApp from './pages/RiderApp.jsx'
import AdminPanel from './pages/AdminPanel.jsx'
import BrandDelivery from './pages/BrandDelivery.jsx'
import NotFound from './pages/NotFound.jsx'
import OfflineBanner from './components/OfflineBanner.jsx'

export default function App() {
  useEffect(() => {
    if (!supabaseConfig.isConfigured) return
    let active = true
    supabase.rpc('get_platform_branding').then(({ data, error }) => {
      if (!active || error) return
      const logo = typeof data?.logo_data === 'string' ? data.logo_data : ''
      const icon = document.querySelector('link[rel~="icon"]')
      if (icon) icon.href = logo || '/favicon.svg'
    }).catch(() => {})
    return () => { active = false }
  }, [])

  return (
    <>
    <OfflineBanner />
    <Routes>
      {/* Restaurant-first URLs. The slug is a readable label; secure IDs/tokens remain authoritative. */}
      <Route path="/:restaurantSlug/order/:restaurantId/:secret/:tableId" element={<CustomerPortal />} />
      <Route path="/:restaurantSlug/delivery/:restaurantId/:secret" element={<BrandDelivery />} />
      <Route path="/:restaurantSlug/rider/:restaurantId/:linkToken" element={<RiderApp />} />
      <Route path="/:restaurantSlug/dashboard" element={<CounterDashboard />} />
      <Route path="/:restaurantSlug/admin" element={<AdminPanel />} />
      <Route path="/:restaurantSlug" element={<LandingPage />} />

      {/* Legacy URLs remain active so previously printed QR codes keep working. */}
      <Route path="/order/:restaurantId/:secret/:tableId" element={<CustomerPortal />} />
      <Route path="/delivery/:restaurantId/:secret" element={<BrandDelivery />} />
      <Route path="/rider/:restaurantId/:linkToken" element={<RiderApp />} />
      <Route path="/dashboard" element={<CounterDashboard />} />
      <Route path="/admin" element={<AdminPanel />} />
      <Route path="/" element={<LandingPage />} />
      <Route path="*" element={<NotFound message="This page doesn't exist." />} />
    </Routes>
    </>
  )
}

import { createBrowserRouter, Navigate } from 'react-router'
import type { ReactNode } from 'react'
import Root from './Root'
import { useStore, type Role } from './lib/store'
import JobsView from './views/JobsView'
import JobDetail from './views/JobDetail'
import SeekerApplications from './views/SeekerApplications'
import ApplicationDetail from './views/ApplicationDetail'
import CvProfile from './views/CvProfile'
import Account from './views/Account'
import EmployerVacancies from './views/EmployerVacancies'
import OfficerQueue from './views/OfficerQueue'
import ManagerDecisions from './views/ManagerDecisions'
import AdminView from './views/AdminView'
import Reports from './views/Reports'
import NotFound from './views/NotFound'

/** Route guard — FR-UA-04 / NFR-SEC-01/02: role-specific pages require sign-in with an allowed role. */
function Guard({ roles, children }: { roles: Role[]; children: ReactNode }) {
  const { user } = useStore()
  if (!user) return <NotFound signIn />
  if (!roles.includes(user.role)) return <NotFound forbidden />
  return <>{children}</>
}
const g = (roles: Role[], el: ReactNode) => <Guard roles={roles}>{el}</Guard>

export const router = createBrowserRouter([
  {
    path: '/',
    Component: Root,
    children: [
      { index: true, Component: JobsView },
      { path: 'jobs/:id', Component: JobDetail },
      { path: 'applications', element: g(['seeker'], <SeekerApplications />) },
      { path: 'applications/:id', element: g(['seeker'], <ApplicationDetail />) },
      { path: 'cv', element: g(['seeker'], <CvProfile />) },
      { path: 'account', element: g(['seeker', 'employer', 'officer', 'manager', 'admin'], <Account />) },
      { path: 'vacancies', element: g(['employer'], <EmployerVacancies />) },
      { path: 'vacancies/:id', element: g(['employer'], <EmployerVacancies />) },
      { path: 'queue', element: g(['officer'], <OfficerQueue />) },
      { path: 'decisions', element: g(['manager'], <ManagerDecisions />) },
      { path: 'reports', element: g(['employer', 'officer', 'manager', 'admin'], <Reports />) },
      { path: 'admin', element: <Navigate to="/admin/users" replace /> },
      { path: 'admin/:tab', element: g(['admin'], <AdminView />) },
      { path: '*', Component: NotFound },
    ],
  },
])

import { Link } from 'react-router'
import { useUI } from '../lib/ui'
import { Button } from '../components/ui'

export default function NotFound({ signIn, forbidden }: { signIn?: boolean; forbidden?: boolean }) {
  const ui = useUI()
  const [code, title, body] = signIn ? ['401', 'Sign in required', 'This page is only available to signed-in users with the right role.']
    : forbidden ? ['403', 'Access denied', 'Your role does not have permission to view this page. The attempt has not changed any data.']
    : ['404', 'Page not found', 'The page you’re looking for doesn’t exist or has moved.']
  return (
    <section className="grid min-h-[60vh] place-items-center py-16 text-center">
      <div>
        <p className="font-mono text-7xl text-primary">{code}</p>
        <h1 className="mt-4 text-3xl font-semibold tracking-tight">{title}</h1>
        <p className="mx-auto mt-3 max-w-md text-muted">{body}</p>
        <div className="mt-8 flex justify-center gap-3">
          {signIn && <Button onClick={() => ui.openAuth('login')}>Sign in</Button>}
          <Link to="/" className="border border-foreground px-5 py-2.5 text-sm font-semibold hover:bg-foreground hover:text-white">Browse vacancies</Link>
        </div>
      </div>
    </section>
  )
}

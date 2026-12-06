// The page frame: choose who you are ("log in as"), the language, light / dark, then one of the pages.
import { useEffect, useState } from "react";
import { getData, setCurrentUser, type Row } from "./api";
import { LanguageSwitch, useT } from "./i18n";
import type { Key } from "./locales/en";
import { useTheme } from "./theme";
import { Badge } from "./ui";
import BedsPage from "./pages/BedsPage";
import DashboardPage from "./pages/DashboardPage";
import AdminPage from "./pages/AdminPage";
import ChatPage from "./pages/ChatPage";

const pages: { key: "beds" | "dashboard" | "admin" | "chat"; icon: string; label: Key; about: Key }[] = [
  { key: "beds", icon: "🛏️", label: "nav.beds", about: "nav.bedsAbout" },
  { key: "dashboard", icon: "📊", label: "nav.dashboard", about: "nav.dashboardAbout" },
  { key: "admin", icon: "🛡️", label: "nav.admin", about: "nav.adminAbout" },
  { key: "chat", icon: "💬", label: "nav.chat", about: "nav.chatAbout" },
];
type PageKey = (typeof pages)[number]["key"];

// What each role may do. Oracle (pkg_security) enforces it; this text only explains it.
const roleNames = ["RECEPTIONIST", "NURSE", "DOCTOR", "ADMINISTRATOR"];
function useRoleText() {
  const { tv } = useT();
  return (roles: unknown) => {
    const role = roleNames.find((r) => String(roles ?? "").toUpperCase().includes(r));
    return role ? tv("roleDoes", role) : "";
  };
}

function ThemeToggle() {
  const { theme, toggle } = useTheme();
  const { t } = useT();
  const dark = theme === "dark";
  return (
    <button onClick={toggle} aria-label={dark ? t("theme.toLight") : t("theme.toDark")}
      title={dark ? t("theme.toLight") : t("theme.toDark")}
      className="flex items-center gap-2 rounded-full border border-line bg-surface px-3 py-1.5 text-sm transition hover:bg-surface-2">
      <span aria-hidden>{dark ? "" : "🌙"}</span>
      <span className="hidden sm:inline">{dark ? t("theme.light") : t("theme.dark")}</span>
    </button>
  );
}

export default function App() {
  const { t, roles } = useT();
  const roleText = useRoleText();
  const [users, setUsers] = useState<Row[]>([]);
  const [userId, setUserId] = useState<number | null>(null);
  const [page, setPage] = useState<PageKey>("beds");
  const [apiError, setApiError] = useState(false);

  const loadUsers = () =>
    getData("users")
      .then((list) => {
        setUsers(list);
        setApiError(false);
      })
      .catch(() => setApiError(true));

  useEffect(() => {
    loadUsers();
  }, []);

  const chooseUser = (id: number) => {
    setUserId(id);
    setCurrentUser(id);
  };

  const me = users.find((u) => u.user_id === userId);
  const current = pages.find((p) => p.key === page)!;
  const needsUser = page === "beds" || page === "admin";

  return (
    <div className="mx-auto max-w-6xl px-4 py-4">
      <header className="mb-4 flex flex-wrap items-center gap-3 border-b border-line pb-4">
        <div className="mr-auto flex items-center gap-3">
          <div className="grid h-10 w-10 place-items-center rounded-xl bg-accent text-lg text-white shadow-sm" aria-hidden>🏥</div>
          <div>
            <h1 className="text-xl font-semibold leading-tight">HBOPAMS</h1>
            <p className="text-sm text-muted">{t("app.subtitle")}</p>
          </div>
        </div>
        <label className="text-sm">
          <span className="mr-2 text-muted">{t("app.loggedInAs")}</span>
          <select className="rounded-lg border border-line bg-surface px-2 py-1.5 text-ink"
            value={userId ?? ""} onChange={(e) => chooseUser(Number(e.target.value))} onFocus={loadUsers}>
            <option value="" disabled>{t("app.chooseUser")}</option>
            {users.map((u) => (
              <option key={String(u.user_id)} value={String(u.user_id)}>
                {u.username} ({roles(u.roles)}){u.active_flag === "N" ? t("app.inactiveSuffix") : ""}
              </option>
            ))}
          </select>
        </label>
        <LanguageSwitch />
        <ThemeToggle />
      </header>

      {apiError && <p className="mb-4 rounded-xl border border-bad-line bg-bad-bg px-4 py-3 text-sm text-bad-ink">{t("app.apiDown")}</p>}

      <nav className="mb-2 grid grid-cols-2 gap-2 md:grid-cols-4">
        {pages.map((p) => (
          <button key={p.key} onClick={() => setPage(p.key)} aria-current={page === p.key ? "page" : undefined}
            className={`rounded-xl border px-3 py-2 text-left transition ${
              page === p.key
                ? "border-accent bg-accent-soft text-accent-text shadow-sm"
                : "border-line bg-surface text-ink hover:-translate-y-0.5 hover:shadow-sm"
            }`}>
            <span className="text-sm font-medium"><span aria-hidden className="mr-1.5">{p.icon}</span>{t(p.label)}</span>
            <span className="mt-0.5 hidden text-xs text-muted sm:block">{t(p.about)}</span>
          </button>
        ))}
      </nav>

      {me && (
        <p className="mb-4 flex flex-wrap items-center gap-2 text-sm text-muted">
          {t("app.youAre")} <strong className="text-ink">{me.username}</strong> <Badge>{roles(me.roles)}</Badge>
          {me.active_flag === "N"
            ? <Badge tone="bad">{t("app.inactiveWarning")}</Badge>
            : roleText(me.roles) && <span>{t("app.thisRole", { text: roleText(me.roles) })}</span>}
        </p>
      )}
      {!me && <p className="mb-4 text-sm text-muted">{t(current.about)}.</p>}

      {!me && needsUser ? (
        <section className="fade-in rounded-xl border border-line bg-surface p-5 shadow-sm">
          <h2 className="text-base font-semibold">{t("app.whoTitle")}</h2>
          <p className="mb-4 text-sm text-muted">{t("app.whoText")}</p>
          <div className="grid gap-2 sm:grid-cols-2 lg:grid-cols-3">
            {users.map((u) => (
              <button key={String(u.user_id)} onClick={() => chooseUser(Number(u.user_id))}
                className="rounded-xl border border-line bg-surface-2 px-3 py-2 text-left transition hover:-translate-y-0.5 hover:border-accent hover:shadow-sm">
                <span className="flex flex-wrap items-center gap-2 text-sm font-medium">
                  {u.username} <Badge>{roles(u.roles)}</Badge>
                  {u.active_flag === "N" && <Badge tone="bad">{t("common.inactive")}</Badge>}
                </span>
                <span className="mt-0.5 block text-xs text-muted">{roleText(u.roles) || "—"}</span>
              </button>
            ))}
          </div>
        </section>
      ) : (
        <main key={page} className="fade-in">
          {page === "beds" && <BedsPage />}
          {page === "dashboard" && <DashboardPage />}
          {page === "admin" && <AdminPage onUsersChanged={loadUsers} />}
          {page === "chat" && <ChatPage />}
        </main>
      )}
    </div>
  );
}

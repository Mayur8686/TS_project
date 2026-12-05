"use client";

import { useEffect, useState } from "react";

import { listUsers, type Role, type UserSummary } from "@/lib/auth";
import { useAuth } from "./AuthProvider";

const ROLES: Role[] = ["viewer", "operator", "approver", "admin"];

export default function AdminAccounts() {
  const { user, register } = useAuth();
  const [users, setUsers] = useState<UserSummary[]>([]);
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);
  const [displayName, setDisplayName] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [role, setRole] = useState<Role>("operator");
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  useEffect(() => {
    if (user?.role !== "admin") {
      setLoading(false);
      return;
    }

    let active = true;
    listUsers()
      .then((accounts) => {
        if (active) setUsers(accounts);
      })
      .catch((err: Error) => {
        if (active) setError(err.message);
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, [user?.role]);

  if (user?.role !== "admin") return null;

  async function createAccount(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    setBusy(true);
    setError(null);
    setNotice(null);

    try {
      const created = await register({
        display_name: displayName.trim(),
        email: email.trim(),
        password,
        role,
      });
      setDisplayName("");
      setEmail("");
      setPassword("");
      setNotice(`Created ${created.email} with the ${created.role} role.`);
      try {
        setUsers(await listUsers());
      } catch (err) {
        setError(`Account created, but the account list could not refresh: ${(err as Error).message}`);
      }
    } catch (err) {
      setError((err as Error).message);
    } finally {
      setBusy(false);
    }
  }

  return (
    <section className="border-y border-white/10 px-6 py-10 md:px-12" id="accounts">
      <div className="mx-auto grid w-full max-w-[1400px] gap-8 lg:grid-cols-[minmax(0,1fr)_minmax(320px,0.8fr)]">
        <div>
          <div className="mb-5 flex items-baseline justify-between gap-4">
            <div>
              <p className="font-mono text-[11px] tracking-[0.3em] text-accent">ADMINISTRATION</p>
              <h2 className="mt-2 font-display text-xl font-extrabold">User accounts</h2>
            </div>
            <span className="font-mono text-xs text-muted">{users.length} total</span>
          </div>
          {loading ? (
            <p className="font-mono text-xs text-muted">Loading accounts…</p>
          ) : users.length ? (
            <ul className="divide-y divide-white/10 border-y border-white/10">
              {users.map((account) => (
                <li key={account.id} className="flex items-center justify-between gap-4 py-3">
                  <div className="min-w-0">
                    <p className="truncate font-mono text-sm text-foreground">{account.display_name}</p>
                    <p className="truncate font-mono text-xs text-muted">{account.email}</p>
                  </div>
                  <span className="shrink-0 font-mono text-[10px] tracking-widest text-accent">
                    {account.role.toUpperCase()}
                  </span>
                </li>
              ))}
            </ul>
          ) : (
            <p className="font-mono text-xs text-muted">No accounts found.</p>
          )}
        </div>

        <form onSubmit={createAccount} className="flex flex-col gap-3 border border-white/10 bg-background/40 p-5">
          <h3 className="font-display text-base font-bold">Add account</h3>
          <input
            value={displayName}
            onChange={(event) => setDisplayName(event.target.value)}
            placeholder="Display name"
            autoComplete="name"
            required
            className="w-full border border-white/15 bg-background/60 px-3 py-2 font-mono text-xs outline-none placeholder:text-muted focus:border-accent"
          />
          <input
            type="email"
            value={email}
            onChange={(event) => setEmail(event.target.value)}
            placeholder="Email"
            autoComplete="username"
            required
            className="w-full border border-white/15 bg-background/60 px-3 py-2 font-mono text-xs outline-none placeholder:text-muted focus:border-accent"
          />
          <input
            type="password"
            value={password}
            onChange={(event) => setPassword(event.target.value)}
            placeholder="Password (12+ characters)"
            autoComplete="new-password"
            minLength={12}
            required
            className="w-full border border-white/15 bg-background/60 px-3 py-2 font-mono text-xs outline-none placeholder:text-muted focus:border-accent"
          />
          <label className="flex items-center justify-between gap-3 font-mono text-[11px] tracking-wider text-muted">
            ROLE
            <select
              value={role}
              onChange={(event) => setRole(event.target.value as Role)}
              className="border border-white/15 bg-background px-2 py-1.5 font-mono text-xs text-foreground outline-none focus:border-accent"
            >
              {ROLES.map((option) => <option key={option} value={option}>{option}</option>)}
            </select>
          </label>
          {error && <p role="alert" className="font-mono text-xs text-red-300">{error}</p>}
          {notice && <p role="status" className="font-mono text-xs text-emerald-300">{notice}</p>}
          <button
            type="submit"
            disabled={busy}
            className="mt-1 border border-accent bg-accent px-4 py-2.5 font-display text-xs font-bold text-background transition-opacity disabled:cursor-not-allowed disabled:opacity-40"
          >
            {busy ? "Creating…" : "Create account"}
          </button>
        </form>
      </div>
    </section>
  );
}
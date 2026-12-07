---
name: auth
description: >-
  Build authentication and authorization in Node/TS apps: sessions vs JWT,
  password, verification and reset flows, OAuth/OIDC login, refresh rotation,
  logout, and roles or ownership checks in one policy module. Prefers a vetted
  library. Triggers: login, signup, session, JWT, refresh token, OAuth, social
  login, roles, permissions.
---

How to build auth. `secure-coding` stays the lens (threat check, A01 and A07 ✘ lists); this skill decides the design and the mechanics.

## Choose before building

- **Don't hand-roll** what a maintained library does. Use the auth library already in the project; otherwise a framework-native one, or a hosted identity provider when the product needs SSO, SAML, enterprise logins or compliance. The choice is an ADR (`adr-decisions`).
- **Sessions by default.** A browser app on your own domain → a server-side session in an `httpOnly`, `secure`, `SameSite=Lax` cookie, with the session stored in the database or Redis. Sessions are simple and revocable.
- **Tokens only when needed:** mobile clients, third-party API consumers, or several services verifying without a call. Then:
  - short-lived access tokens (5–15 min);
  - refresh tokens that rotate on every use, stored hashed server-side, with reuse detection that revokes the whole family;
  - in a browser, never store tokens in `localStorage`.

## Flows

- **Passwords:** argon2id (or bcrypt with cost ≥ 12); minimum 8 characters, no composition rules; rehash on login when parameters change. Signup, login and reset answers never reveal whether an account exists.
- **Email verification and reset:** 32 random bytes, stored hashed, single use, short expiry (reset 30–60 min, verification 24 h). A reset or password change ends every other session.
- **OAuth/OIDC:** authorization code with PKCE; check `state` and `nonce`. Key the identity on provider + `sub`, never on email. Link to an existing account only when the provider marks the email verified.
- **Session lifecycle:** new session id on login and on privilege change; idle and absolute timeouts; logout deletes the server-side session; "sign out everywhere" deletes all of the user's sessions.
- **Abuse:** rate limit login, signup, reset and OTP by account and by IP; lock out progressively, never permanently.
- **MFA** when the product moves money or holds sensitive data: TOTP with recovery codes, and step-up before sensitive actions.

## Authorization

- **Deny by default.** Authentication at the edge (global guard or middleware) resolves `principal = { id, roles, tenantId }`. Public routes opt out explicitly.
- **One policy module** decides: `can(principal, action, resource)`, called by use cases. No `if (user.role === 'admin')` scattered in controllers.
- **Resource level:** load data scoped to the principal (`where ownerId = :me`, `where tenantId = :tenant`). Another user's resource answers 404 to avoid confirming it exists, or 403 where the product needs it.
- **Roles are data,** few and coarse (RBAC). Attribute or relationship rules only when roles stop fitting.
- **Per framework:**
  - Nest: global `AuthGuard` with a `@Public()` opt-out, and a policy guard or a policy call in the provider.
  - Express: `requireAuth` on routers, policy calls in services.
  - Nuxt: server middleware protects `server/api`; route middleware is only for UX.

## Tests

Following `test-strategy`, integration tests for:
- unauthenticated → 401;
- another user's resource → 404/403;
- expired, reused or tampered token or reset link;
- login rate limit;
- logout and password change ending sessions;
- an OAuth callback with a wrong `state`.

## Self-check

- [ ] Library or provider chosen and recorded; nothing hand-rolled that it covers.
- [ ] Sessions in httpOnly cookies, or short tokens with rotating hashed refresh tokens.
- [ ] Reset and verification tokens random, hashed, single use, expiring; sessions end on reset.
- [ ] OAuth with PKCE, `state`, `nonce`; identity keyed on `sub`.
- [ ] Deny by default; one policy module; queries scoped to the principal.
- [ ] Account enumeration and brute force covered.

## Out of scope

- OWASP checklist, threat check and audit → `secure-coding`.
- Secrets, signing keys and provider credentials → `env-config`.
- Users, sessions and tokens tables and migrations → `database-persistence`.
- Error bodies for 401/403 → `api-responses`; login and signup UI → the frontend skills.

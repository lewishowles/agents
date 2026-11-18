# Frontend security

Read this when handling user input, rendering dynamic content, managing auth state, or reviewing client-side code for security. For `VITE_` environment variables and the build, see [Vite](vite.md#security).

## XSS

Never put untrusted data into HTML without escaping or sanitising it. Vue templates encode `{{ value }}` by default; the risk comes from bypasses:

- `v-html` and `innerHTML` render raw HTML. Use them only with content you control or have sanitised.
- A dynamic `href` or `src` can carry a `javascript:` URI. Validate it before binding.

When `v-html` is unavoidable, sanitise with DOMPurify first, and never bind a prop straight to it:

```javascript
const safeHtml = computed(() => DOMPurify.sanitize(props.richContent));
```

## URLs and redirects

- Validate `href` and `src` against an allowlist of protocols (`https:`, `http:`). Reject `javascript:`, `data:`, and protocol-relative URLs.
- Never build a redirect target from an unvalidated query parameter. Accept only a path that the browser resolves to the same origin. Let the URL parser decide, because browsers read `//host`, `/\host`, and paths with tabs or line breaks as other sites:

```javascript
function isSafeRedirect(url) {
	if (typeof url !== "string" || !url.startsWith("/")) {
		return false;
	}

	return new URL(url, location.origin).origin === location.origin;
}

router.push(isSafeRedirect(next) ? next : "/");
```

## Content Security Policy

CSP is the second line of defence after output encoding.

- Start from `default-src 'self'`, add `script-src` and `style-src` with a nonce, and limit `connect-src` and `img-src` to what the app uses.
- Avoid `'unsafe-inline'` and `'unsafe-eval'`; they defeat the purpose.
- Roll out in `Content-Security-Policy-Report-Only` mode first.
- Set `frame-ancestors 'none'` (or `X-Frame-Options: DENY`) to prevent clickjacking. Relax it only for development preview iframes.

Also check the server or CDN sets `X-Content-Type-Options: nosniff`, `Referrer-Policy: strict-origin-when-cross-origin`, a restrictive `Permissions-Policy`, and `Strict-Transport-Security` on HTTPS.

## Authentication tokens

- Prefer server-set `httpOnly` cookies over script-readable `localStorage` or `sessionStorage`. Send a CSRF token with state-changing requests when using cookie auth.
- When cookies are not viable, keep the token in memory only (a module-scoped ref, not `window.*`); it will not survive a refresh.
- Never log a token, put one in a URL, or include one in an error message.

## Secrets

Every `VITE_` variable is inlined into the shipped bundle and is public. Private keys and signing secrets stay server-side. Keep `.env.local` and `.env.*.local` in `.gitignore`, and audit with `rg "VITE_.*(KEY|SECRET|TOKEN)"` before shipping.

## Input and uploads

- Client-side validation is for user experience; the server must validate again. Prefer an allowlist over a denylist, check type, format, length, and range, and keep regular expressions simple on user input (ReDoS).
- `file.type` comes from the extension and can be spoofed. Check type and size on the client for feedback only; the server must sniff the real content.
- Never assign user input to `element.style.cssText` or a `<style>` tag. Set individual validated properties or CSS custom properties.

## Third-party code

- Add `integrity` and `crossorigin="anonymous"` to any CDN script or stylesheet you do not control.
- Run `bun audit` (or `npm audit`) regularly and fix high and critical issues before shipping.
- Review changelogs before upgrading security-sensitive packages (`dompurify`, auth libraries), and be cautious of versions published in the last 24 hours, since malicious releases are often pulled within a day.
- Keep postinstall-script blocking on unless a package needs it.

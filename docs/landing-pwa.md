# Landing page / PWA

The home route (`/`) renders the Persian RTL mobile-first Fito landing page. It is explicitly an **early product concept**; the workout data-entry features shown in the illustrative phone mockup are not implemented.

## Routes
- `/`: public landing page
- `/profile/`: static, sample-data Persian RTL profile UI prototype (no authentication or persistence)
- `/join/`: POST-only early-access signup (Django CSRF protected)
- `/health/`: health endpoint; returns `{"status":"ok"}`
- `/manifest.webmanifest`: PWA manifest
- `/sw.js`: service worker

## UI and asset delivery
Django templates: `landing/templates/landing/index.html`. CSS, JS, and SVG icons: `landing/static/landing/`. WhiteNoise serves collected static assets without a second frontend container; the Dockerfile runs `collectstatic`.

App is reachable only through Docker's external `public_proxy` network (`workout-fito:8000`). There is no host port mapping. Nginx lives in `amdkna/nginx-edge-noyan`.

## Lead capture
The `EarlyAccessSignup` model stores a normalized, unique email and signup timestamp in PostgreSQL. The form requires consent, uses CSRF protection, validates email and includes a honeypot field. No bulk-email system, unsubscribe endpoint, or dashboard is implemented yet. Do not send marketing emails without adding a removal mechanism and appropriate email workflow. Avoid sharing users' addresses in logs.

## Verification
```bash
docker compose exec -T web python manage.py check
docker compose exec -T web python manage.py test landing
docker compose exec -T web python manage.py showmigrations landing
docker exec edge_nginx wget -S -O- --header='Host: workout.webigram.ir' http://workout-fito:8000/
curl -I -H 'Host: workout.webigram.ir' http://127.0.0.1/
curl -i -H 'Host: workout.webigram.ir' http://127.0.0.1/manifest.webmanifest
```

## Deployment verification notes

The main-branch deployment workflow validates that the web container has **no published host ports**, by inspecting Docker's network port bindings instead of calling `docker port` for an unpublished port (which prints an error). The service remains reachable internally via `public_proxy` at `workout-fito:8000`.

The profile navigation test in `landing/tests.py` checks the current prototype heading and sample-data label, not the removed `coming soon` placeholder. This prevents a false failure after updating the profile design. Run `python manage.py test landing --noinput` after any profile text changes.

## PWA prerequisite
Browsers require HTTPS (or localhost) to register service workers and offer installation. The current `workout.webigram.ir` Nginx config is **HTTP-only**. Landing functionality works on HTTP, but PWA installation and offline behavior will require a valid TLS certificate and HTTPS vhost before public release. SVG icons are included; PNG icons may improve platform compatibility later.

## Profile UI prototype

The `/profile/` page is a **visual starting point**, not a working account area. It is implemented only in `landing/templates/landing/profile.html`, with page-scoped CSS and JavaScript so no application-wide design, authentication, database models, or deployment configuration are changed.

The sample profile contains personal details, illustrative workout statistics, a weekly goal progress bar, and recent training sessions. “Edit information” allows temporary editing in the browser page only; the submit handler does not send data to the server or store it. Refreshing the page resets the sample values. All people, statistics, and workout logs on this page are fictional.

Before implementing real user accounts, explicitly agree on registration/login method, user model, stored fields, workout data sources, and permissions. Do not treat the mock figures or sample data as real training history.

Workflow: develop on `feat/profile-ui-prototype`, document the behavior here, then merge into `main` to trigger the normal main-branch deployment workflow. The branch itself does not change CI/CD configuration.

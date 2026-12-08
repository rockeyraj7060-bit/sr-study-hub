# SR_study_hub_for_student

Study material website. Students enter a name only; the admin panel uses Supabase email OTP login.

## Files
- `index.html` - the website (single file)
- `setup.sql` - roles, signup trigger, first admin (run in Supabase SQL Editor)

## Setup
1. Create a Supabase project. Run your tables and RLS script, then `setup.sql`.
2. In `index.html`, set `SUPABASE_URL` and `SUPABASE_ANON_KEY` (anon key only, never service_role).
3. (Admin login only) Authentication > Email Templates: put `{{ .Token }}` in both "Magic Link" and "Confirm signup".
4. Authentication > SMTP: add a custom SMTP provider for real traffic.
5. Authentication > URL Configuration: set Site URL to your live link.

## Deploy
Upload this folder to GitHub, then connect the repo to Netlify, Vercel or GitHub Pages.

## First admin
Create your user in Supabase: Authentication > Users > Add user (tick Auto Confirm). Then run the last UPDATE in `setup.sql` with that email. Admin login works only for existing accounts.

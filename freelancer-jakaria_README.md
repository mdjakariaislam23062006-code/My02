# Freelancer Jakaria

Founder-led digital marketing agency website and client work-order portal. Built with React, Vite, Supabase, and Netlify Functions.

## What is included

- Responsive public pages: home, founder/about, nine services, concept case studies with category filters, estimate calculator, and contact.
- Email/password Supabase Auth for client and owner accounts. The client portal is account-scoped by database row-level security.
- Work-order submission with server-side validation, generated order number, private owner/client email notifications, order progress, updates, payment status, client reference-file uploads, and private deliverable downloads.
- Owner order-management view for status, progress, client updates, payment status, deliverable uploads, client-review moderation, and portfolio case-study CRUD.
- Supabase schema for profiles, clients, orders, project updates, projects, portfolio, testimonials, reviews, payments, notifications, reference files, and deliverables; private storage buckets and policies are included.
- Netlify configuration, function entry points, metadata, robots file, sitemap, and environment variable template.

The portfolio cards are expressly labeled **concept projects**. They do not represent commissioned client work, testimonials, or performance results. The estimate calculator is a preliminary USD planning guide, not a quote. Social handles, a founder photograph, and approved case studies should be added when supplied.

## Run locally

Requirements: Node.js 20 or later and npm.

```sh
npm install
cp .env.example .env
npm run dev
```

Set `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` in `.env` to enable account features. Public marketing pages work without Supabase. To exercise Netlify Functions locally, install the Netlify CLI and run `netlify dev`; set the server-side variables in Netlify/local function environment, and set `SITE_URL` to the origin that serves the site (usually `http://localhost:8888` under `netlify dev`). Vite's standalone dev server does not run Netlify Functions.

## Supabase setup

1. Create a Supabase project and open **SQL Editor**.
2. Run `supabase/schema.sql` once. It creates the relational tables, signup profile/client trigger, RLS policies, and a private `deliverables` bucket with a 20 MB file limit.
3. In **Authentication → URL Configuration**, set the production Site URL and add local and deployed redirect URLs.
4. Configure email verification and password recovery in Supabase Auth. Keep email verification enabled: work-order submission requires a verified account.
5. Register the owner account using `mdjakariaislam23062006@gmail.com`. Verify it, then run this in the SQL Editor:

   ```sql
   update public.profiles
   set role = 'admin'
   where id = (
     select id from auth.users
     where lower(email) = lower('mdjakariaislam23062006@gmail.com')
   );
   ```

6. Never put the Supabase `service_role` key in this frontend. This project uses the public anon key with the signed-in user's JWT for work-order inserts; RLS remains active.

### Access model

- A signup trigger creates a `client` profile and client record. Users cannot assign themselves an admin role.
- Clients can read only their own profile, orders, updates, payment status, and deliverables. Clients cannot update order status/progress.
- Admin authority comes from the protected `profiles.role` database value. RLS is authoritative; hiding admin UI is not treated as an access control.
- The storage bucket is private. The owner uploads deliverables; clients can read only files under their own order ID.
- Admin promotion is a manual SQL operation. Do not expose a public admin signup flow.

## Email setup

The Netlify Functions use Resend's HTTPS API. Verify a sender domain in Resend, then configure:

- `RESEND_API_KEY` — server-side Resend secret.
- `EMAIL_FROM` — verified sender, for example `Freelancer Jakaria <hello@your-domain.com>`.
- `OWNER_EMAIL` — defaults to `mdjakariaislam23062006@gmail.com`.
- `SITE_URL` — exact site origin (scheme + host, no path); used to reject cross-origin requests.
- `SUPABASE_URL` and `SUPABASE_ANON_KEY` — server-side aliases for the public Supabase URL/key used by the order function.

The contact function sends the owner an inquiry and the sender a receipt. The order function writes to Supabase first, then sends owner and client messages. If email delivery fails after the database write, the function returns the order ID and an explicit warning; the order remains visible in the private owner dashboard. Check Netlify function logs and configure provider-side abuse/rate controls before promoting the public contact form.

## Netlify deployment

1. Push this folder to a GitHub repository you control.
2. In Netlify, choose **Add new site → Import an existing project**, connect the repository, and keep the detected build command `npm run build`, publish directory `dist`, and functions directory `netlify/functions` from `netlify.toml`.
3. Add the environment variables listed in `.env.example` in **Site configuration → Environment variables**. `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` are public browser settings; the `RESEND_API_KEY` must remain server-side. Never add a Supabase service-role key.
4. Set `SITE_URL` to the production site's exact HTTPS origin. Set Supabase Auth's Site URL and redirect allowlist to the same domain.
5. Deploy. Replace `YOUR_DOMAIN` in `public/robots.txt` and `public/sitemap.xml`, and set the canonical/social metadata in `index.html` to the live brand URL.
6. Test sign-up and email verification, sign in with a client account, submit a work order, verify owner/client emails, promote the owner account, then test status changes and a private deliverable download with a separate client account.

## GitHub upload

```sh
git init
git add .
git commit -m "Build Freelancer Jakaria agency platform"
git branch -M main
git remote add origin https://github.com/YOUR_ACCOUNT/YOUR_REPOSITORY.git
git push -u origin main
```

Do not commit `.env`, provider secrets, Supabase service-role credentials, real client records, or unapproved portfolio assets. Add approved client examples only after obtaining permission and verifying the stated results.

## Pricing and content

The estimate rates live in `src/pages/Marketing.jsx` (`serviceRates`) and are intentionally broad USD planning inputs. Review and adjust them to the actual business pricing before launch. The portfolio's illustrative concept data lives in `src/data.js`; replace it with approved, truthful work. No social profile handles or founder photograph were provided, so the site does not fabricate either.

## Validation

```sh
npm run build
```

The database, authentication emails, Resend delivery, storage policies, and per-account access need to be exercised in the configured Supabase/Netlify projects before production use; they cannot be verified without those project credentials.

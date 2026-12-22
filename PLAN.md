# NAVKAR MOTORS OS: Phase 1

## Stack
React + TypeScript + Vite + Tailwind; Supabase (Postgres, Auth, Storage); Cloudflare Pages; Tauri for Windows.

## Architecture
Web / PWA / Tauri -> Supabase (one database). Reads go through Row Level Security.
Financial writes go only through Postgres functions, each a single transaction:
confirm_invoice, record_payment, convert_estimate, cancel_invoice, record_purchase, adjust_stock.
Each checks the user's role, recalculates totals on the server, and uses request_id to block duplicates.

## Folders
src/app (routes, layout) | src/features (billing, credit, estimates, inventory, ...) |
src/i18n (en.json, gu.json) | src/theme | src/lib | src-tauri | supabase/migrations | tests

## Roles
Owner: everything. Staff: bill, estimate, receive payment, add customers; no purchase costs, expenses or settings.

## Backup targets (proposed, to be tested)
RPO 24 hours (Supabase Pro daily backup); RTO 4 hours. Add a weekly off-site pg_dump.

## Assumption
Saving bills needs internet. Offline billing would change this design.

## Next: Phase 2
Project setup, login, server functions, storage rules, language and theme foundation, tests.

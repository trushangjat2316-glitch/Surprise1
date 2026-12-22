# NAVKAR MOTORS OS
Smart Automobile Spare Parts Management System. Plan: docs/PLAN.md

## Database setup
1. Create a Supabase project (region: Mumbai).
2. SQL Editor: run supabase/migrations/0001_schema.sql once.
3. Authentication: add the owner user, then run
   `insert into profiles(id,full_name,role) values ('<user id>','<name>','owner');`
4. Turn off public sign-ups.

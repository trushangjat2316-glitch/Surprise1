-- NAVKAR MOTORS OS: core schema. Money = integer paise. Quantity = numeric(12,3).
create type user_role as enum ('owner','staff');
create type invoice_status as enum ('draft','confirmed','cancelled');
create type estimate_status as enum ('draft','sent','accepted','rejected','expired','converted');
create type pay_mode as enum ('cash','upi','bank');

create table profiles(id uuid primary key references auth.users, full_name text not null,
  role user_role not null default 'staff', active boolean not null default true,
  language text not null default 'gu' check(language in('en','gu')),
  theme text not null default 'system' check(theme in('light','dark','system')));
create table shop_settings(id boolean primary key default true check(id), shop_name text not null default 'NAVKAR MOTORS',
  address text, phone text, gstin text, logo_path text, signature_path text, header text, footer text, terms text,
  invoice_prefix text not null default 'NM', paper_size text not null default 'A4',
  invoice_language text not null default 'both' check(invoice_language in('en','gu','both')),
  print_settings jsonb not null default '{}');
create table document_counters(doc_type text, fy text, last_no bigint not null default 0, primary key(doc_type,fy));
create table customers(id uuid primary key default gen_random_uuid(), name text not null, mobile text, address text,
  created_at timestamptz not null default now());
create index on customers(mobile);
create table vehicles(id uuid primary key default gen_random_uuid(), customer_id uuid not null references customers, reg_no text not null,
  unique(customer_id,reg_no));
create table categories(id uuid primary key default gen_random_uuid(), name_en text not null unique, name_gu text);
create table suppliers(id uuid primary key default gen_random_uuid(), name text not null, mobile text, gstin text, address text);
create table products(id uuid primary key default gen_random_uuid(), name text not null, sku text unique, barcode text unique,
  category_id uuid references categories, brand text, supplier_id uuid references suppliers,
  mrp_paise bigint not null check(mrp_paise>=0), sell_paise bigint not null check(sell_paise>=0),
  gst_bp int not null default 0 check(gst_bp between 0 and 10000), hsn text,
  stock_qty numeric(12,3) not null default 0, min_qty numeric(12,3) not null default 0, active boolean not null default true);
create table product_costs(product_id uuid primary key references products, purchase_paise bigint not null check(purchase_paise>=0));

create table invoices(id uuid primary key default gen_random_uuid(), request_id uuid not null unique,
  invoice_no text unique, status invoice_status not null default 'draft', customer_id uuid references customers,
  vehicle_id uuid references vehicles, subtotal_paise bigint not null default 0, discount_paise bigint not null default 0,
  tax_paise bigint not null default 0, total_paise bigint not null default 0, language text not null default 'both',
  shop_snapshot jsonb, created_by uuid references profiles, created_at timestamptz not null default now(),
  cancel_reason text, check(status='draft' or invoice_no is not null));
create table estimates(id uuid primary key default gen_random_uuid(), estimate_no text not null unique,
  status estimate_status not null default 'draft', customer_id uuid references customers, vehicle_id uuid references vehicles,
  total_paise bigint not null default 0, valid_until date, notes text, language text not null default 'both',
  invoice_id uuid unique references invoices, created_at timestamptz not null default now(),
  check((status='converted')=(invoice_id is not null)));
create table invoice_items(id uuid primary key default gen_random_uuid(), invoice_id uuid not null references invoices,
  product_id uuid references products, name text not null, hsn text, qty numeric(12,3) not null check(qty>0),
  mrp_paise bigint not null, rate_paise bigint not null, discount_paise bigint not null default 0,
  gst_bp int not null default 0, tax_paise bigint not null default 0, total_paise bigint not null);
create table estimate_items(id uuid primary key default gen_random_uuid(), estimate_id uuid not null references estimates,
  product_id uuid references products, name text not null, qty numeric(12,3) not null check(qty>0),
  mrp_paise bigint not null, discount_paise bigint not null default 0, total_paise bigint not null);

create table payments(id uuid primary key default gen_random_uuid(), request_id uuid not null, receipt_no text unique,
  customer_id uuid references customers, mode pay_mode not null, amount_paise bigint not null check(amount_paise<>0),
  reverses_id uuid unique references payments, created_by uuid references profiles,
  created_at timestamptz not null default now(), unique(request_id,mode));
create table payment_allocations(payment_id uuid references payments, invoice_id uuid references invoices,
  amount_paise bigint not null, primary key(payment_id,invoice_id));
-- amount_paise: positive = customer owes more, negative = customer paid. Balance = sum.
create table customer_ledger(id bigint generated always as identity primary key, customer_id uuid not null references customers,
  entry_type text not null check(entry_type in('opening','sale','payment','credit_note','reversal')),
  amount_paise bigint not null, invoice_id uuid references invoices, payment_id uuid references payments,
  note text, created_by uuid references profiles, created_at timestamptz not null default now());
create index on customer_ledger(customer_id,id);
create table purchases(id uuid primary key default gen_random_uuid(), request_id uuid not null unique,
  supplier_id uuid not null references suppliers, bill_no text, bill_date date not null,
  total_paise bigint not null, paid_paise bigint not null default 0);
create table purchase_items(id uuid primary key default gen_random_uuid(), purchase_id uuid not null references purchases,
  product_id uuid not null references products, qty numeric(12,3) not null check(qty>0), cost_paise bigint not null);
create table stock_movements(id bigint generated always as identity primary key, product_id uuid not null references products,
  qty numeric(12,3) not null check(qty<>0), reason text not null, invoice_id uuid references invoices,
  purchase_id uuid references purchases, created_by uuid references profiles, created_at timestamptz not null default now());
create table expenses(id uuid primary key default gen_random_uuid(), spent_on date not null, category text not null,
  amount_paise bigint not null check(amount_paise>0), note text);
create table document_attachments(id uuid primary key default gen_random_uuid(), entity text not null, entity_id uuid not null,
  storage_path text not null unique, file_name text not null, size_bytes bigint not null check(size_bytes<=10485760),
  uploaded_by uuid references profiles, created_at timestamptz not null default now());
create table audit_logs(id bigint generated always as identity primary key, actor uuid, action text not null,
  table_name text not null, old_row jsonb, new_row jsonb, at timestamptz not null default now());

create function block_change() returns trigger language plpgsql as
$$ begin raise exception '% is append-only', tg_table_name; end $$;
create function audit() returns trigger language plpgsql security definer set search_path=public as
$$ begin insert into audit_logs(actor,action,table_name,old_row,new_row)
  values(auth.uid(),tg_op,tg_table_name,to_jsonb(old),to_jsonb(new)); return coalesce(new,old); end $$;
create function my_role() returns user_role language sql stable security definer set search_path=public as
$$ select role from profiles where id=auth.uid() and active $$;

do $$ declare t text; begin
  foreach t in array array['customer_ledger','stock_movements','payments','payment_allocations','audit_logs'] loop
    execute format('create trigger no_change before update or delete on %I for each row execute function block_change()',t);
  end loop;
  foreach t in array array['shop_settings','profiles','customers','products','product_costs','invoices','estimates','expenses'] loop
    execute format('create trigger audit after insert or update or delete on %I for each row execute function audit()',t);
  end loop;
  -- RLS on everything. No policy = no access from the app.
  for t in select tablename from pg_tables where schemaname='public' loop
    execute format('alter table %I enable row level security',t);
  end loop;
  -- Active users can read.
  foreach t in array array['shop_settings','customers','vehicles','categories','suppliers','products','invoices','invoice_items',
    'estimates','estimate_items','payments','payment_allocations','customer_ledger','stock_movements','document_attachments'] loop
    execute format('create policy staff_read on %I for select using (my_role() is not null)',t);
  end loop;
  foreach t in array array['customers','vehicles'] loop
    execute format('create policy staff_add on %I for insert with check (my_role() is not null)',t);
    execute format('create policy staff_edit on %I for update using (my_role() is not null)',t);
  end loop;
  -- Owner only.
  foreach t in array array['shop_settings','profiles','categories','suppliers','product_costs','expenses'] loop
    execute format('create policy owner_all on %I for all using (my_role()=''owner'') with check (my_role()=''owner'')',t);
  end loop;
  foreach t in array array['purchases','purchase_items','audit_logs'] loop
    execute format('create policy owner_read on %I for select using (my_role()=''owner'')',t);
  end loop;
end $$;
create policy own_profile on profiles for select using (id=auth.uid());
create policy owner_add on products for insert with check (my_role()='owner');
create policy owner_edit on products for update using (my_role()='owner');
-- Bills, payments, estimates, purchases and stock are written only by server functions (Phase 2-4).
insert into shop_settings default values;

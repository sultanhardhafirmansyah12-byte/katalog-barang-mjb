-- MJB catalog database schema
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  role text not null default 'staff' check (role in ('admin','staff')),
  created_at timestamptz not null default now()
);

create or replace function public.is_mjb_staff()
returns boolean language sql stable security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles
    where user_id = auth.uid() and role in ('admin','staff')
  );
$$;

create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  code text,
  category_id uuid references public.categories(id) on delete set null,
  category_name text not null default 'Lainnya',
  price numeric(14,2) not null check (price >= 0),
  image_url text,
  emoji text default '📦',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.customers (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  phone text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists customers_phone_unique on public.customers(phone) where phone is not null and phone <> '';

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  order_number text not null unique default ('MJB-' || to_char(now(),'YYMMDD') || '-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,6))),
  customer_id uuid references public.customers(id) on delete set null,
  customer_name text not null,
  customer_phone text,
  notes text,
  status text not null default 'baru' check (status in ('baru','diproses','selesai','dibatalkan')),
  total numeric(14,2) not null default 0 check (total >= 0),
  created_at timestamptz not null default now()
);

create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  product_id uuid references public.products(id) on delete set null,
  product_name text not null,
  product_code text,
  unit_price numeric(14,2) not null check (unit_price >= 0),
  quantity integer not null check (quantity > 0),
  subtotal numeric(14,2) not null check (subtotal >= 0)
);

alter table public.profiles enable row level security;
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.customers enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;

drop policy if exists "Staff can read profiles" on public.profiles;
create policy "Staff can read profiles" on public.profiles for select to authenticated using (public.is_mjb_staff());
drop policy if exists "Public can read categories" on public.categories;
create policy "Public can read categories" on public.categories for select to anon, authenticated using (true);
drop policy if exists "Staff manage categories" on public.categories;
create policy "Staff manage categories" on public.categories for all to authenticated using (public.is_mjb_staff()) with check (public.is_mjb_staff());
drop policy if exists "Public read active products" on public.products;
create policy "Public read active products" on public.products for select to anon, authenticated using (is_active = true or public.is_mjb_staff());
drop policy if exists "Staff manage products" on public.products;
create policy "Staff manage products" on public.products for all to authenticated using (public.is_mjb_staff()) with check (public.is_mjb_staff());
drop policy if exists "Staff read customers" on public.customers;
create policy "Staff read customers" on public.customers for select to authenticated using (public.is_mjb_staff());
drop policy if exists "Staff manage customers" on public.customers;
create policy "Staff manage customers" on public.customers for all to authenticated using (public.is_mjb_staff()) with check (public.is_mjb_staff());
drop policy if exists "Staff read orders" on public.orders;
create policy "Staff read orders" on public.orders for select to authenticated using (public.is_mjb_staff());
drop policy if exists "Staff update orders" on public.orders;
create policy "Staff update orders" on public.orders for update to authenticated using (public.is_mjb_staff()) with check (public.is_mjb_staff());
drop policy if exists "Staff read order items" on public.order_items;
create policy "Staff read order items" on public.order_items for select to authenticated using (public.is_mjb_staff());

insert into public.categories(name) values
('Kran & Plumbing'),('Perkakas Tangan'),('Mesin & Listrik'),('Bangunan'),
('Paku, Baut & Aksesoris'),('Perlengkapan Taman'),('Bahan Bangunan'),('Lainnya')
on conflict (name) do nothing;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('mjb-product-images','mjb-product-images',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

drop policy if exists "Public view MJB product images" on storage.objects;
create policy "Public view MJB product images" on storage.objects for select to anon, authenticated using (bucket_id = 'mjb-product-images');
drop policy if exists "Staff upload MJB product images" on storage.objects;
create policy "Staff upload MJB product images" on storage.objects for insert to authenticated with check (bucket_id = 'mjb-product-images' and public.is_mjb_staff());
drop policy if exists "Staff update MJB product images" on storage.objects;
create policy "Staff update MJB product images" on storage.objects for update to authenticated using (bucket_id = 'mjb-product-images' and public.is_mjb_staff()) with check (bucket_id = 'mjb-product-images' and public.is_mjb_staff());
drop policy if exists "Staff delete MJB product images" on storage.objects;
create policy "Staff delete MJB product images" on storage.objects for delete to authenticated using (bucket_id = 'mjb-product-images' and public.is_mjb_staff());

create or replace function public.create_mjb_order(
  p_customer_name text,
  p_customer_phone text,
  p_notes text,
  p_items jsonb
) returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare
  v_order_id uuid;
  v_customer_id uuid;
  v_total numeric(14,2) := 0;
  v_item jsonb;
  v_product public.products%rowtype;
  v_qty integer;
begin
  if coalesce(trim(p_customer_name),'') = '' then
    raise exception 'Nama pelanggan wajib diisi';
  end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Keranjang kosong';
  end if;

  if nullif(trim(p_customer_phone),'') is not null then
    insert into public.customers(name,phone)
    values (trim(p_customer_name),trim(p_customer_phone))
    on conflict (phone) where phone is not null and phone <> ''
    do update set name=excluded.name, updated_at=now()
    returning id into v_customer_id;
  else
    insert into public.customers(name) values(trim(p_customer_name))
    returning id into v_customer_id;
  end if;

  insert into public.orders(customer_id,customer_name,customer_phone,notes,total)
  values(v_customer_id,trim(p_customer_name),nullif(trim(p_customer_phone),''),p_notes,0)
  returning id into v_order_id;

  for v_item in select * from jsonb_array_elements(p_items) loop
    v_qty := (v_item->>'quantity')::integer;
    if v_qty < 1 or v_qty > 999 then raise exception 'Jumlah barang tidak valid'; end if;
    select * into v_product from public.products
      where id = (v_item->>'product_id')::uuid and is_active = true;
    if not found then raise exception 'Produk tidak ditemukan atau tidak aktif'; end if;
    v_total := v_total + (v_product.price * v_qty);
    insert into public.order_items(order_id,product_id,product_name,product_code,unit_price,quantity,subtotal)
    values(v_order_id,v_product.id,v_product.name,v_product.code,v_product.price,v_qty,v_product.price*v_qty);
  end loop;

  update public.orders set total=v_total where id=v_order_id;
  return jsonb_build_object('id',v_order_id,'total',v_total,
    'order_number',(select order_number from public.orders where id=v_order_id));
end;
$$;

grant execute on function public.create_mjb_order(text,text,text,jsonb) to anon, authenticated;

create or replace view public.sales_daily
with (security_invoker = true) as
select date_trunc('day',created_at)::date as sale_date,
       count(*) as order_count,
       coalesce(sum(total) filter (where status <> 'dibatalkan'),0) as gross_sales
from public.orders
group by date_trunc('day',created_at)::date;

grant select on public.sales_daily to authenticated;

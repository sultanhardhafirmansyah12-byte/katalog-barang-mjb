alter table public.products add column if not exists price_per_dozen numeric(14,2) check (price_per_dozen is null or price_per_dozen >= 0);
alter table public.order_items add column if not exists unit text not null default 'pcs' check (unit in ('pcs','lusin'));

create or replace function public.create_mjb_order(
 p_customer_name text, p_customer_phone text, p_notes text, p_items jsonb
) returns jsonb language plpgsql security definer set search_path=public as $$
declare
 v_order_id uuid; v_customer_id uuid; v_total numeric(14,2):=0;
 v_item jsonb; v_product public.products%rowtype; v_qty integer;
 v_unit text; v_unit_price numeric(14,2);
begin
 if coalesce(trim(p_customer_name),'')='' then raise exception 'Nama pelanggan wajib diisi'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Keranjang kosong'; end if;
 if nullif(trim(p_customer_phone),'') is not null then
  insert into public.customers(name,phone) values(trim(p_customer_name),trim(p_customer_phone))
  on conflict (phone) where phone is not null and phone<>'' do update set name=excluded.name,updated_at=now()
  returning id into v_customer_id;
 else
  insert into public.customers(name) values(trim(p_customer_name)) returning id into v_customer_id;
 end if;
 insert into public.orders(customer_id,customer_name,customer_phone,notes,total)
 values(v_customer_id,trim(p_customer_name),nullif(trim(p_customer_phone),''),p_notes,0) returning id into v_order_id;
 for v_item in select * from jsonb_array_elements(p_items) loop
  v_qty:=(v_item->>'quantity')::integer; v_unit:=coalesce(v_item->>'unit','pcs');
  if v_qty<1 or v_qty>999 then raise exception 'Jumlah barang tidak valid'; end if;
  if v_unit not in ('pcs','lusin') then raise exception 'Satuan tidak valid'; end if;
  select * into v_product from public.products where id=(v_item->>'product_id')::uuid and is_active=true;
  if not found then raise exception 'Produk tidak ditemukan atau tidak aktif'; end if;
  if v_unit='lusin' then
   v_unit_price:=v_product.price_per_dozen;
   if v_unit_price is null then raise exception 'Harga per lusin belum diatur untuk produk %',v_product.name; end if;
  else v_unit_price:=v_product.price; end if;
  v_total:=v_total+(v_unit_price*v_qty);
  insert into public.order_items(order_id,product_id,product_name,product_code,unit_price,quantity,subtotal,unit)
  values(v_order_id,v_product.id,v_product.name,v_product.code,v_unit_price,v_qty,v_unit_price*v_qty,v_unit);
 end loop;
 update public.orders set total=v_total where id=v_order_id;
 return jsonb_build_object('id',v_order_id,'total',v_total,'order_number',(select order_number from public.orders where id=v_order_id));
end; $$;
grant execute on function public.create_mjb_order(text,text,text,jsonb) to anon,authenticated;
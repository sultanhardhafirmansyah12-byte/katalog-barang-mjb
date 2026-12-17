# Integrasi Supabase — Katalog Barang MJB

Project Supabase: `https://qzcztuggaifzuicmetxe.supabase.co`

## 1. Pasang struktur database
1. Buka Supabase Dashboard dan pilih project MJB.
2. Buka **SQL Editor** → **New query**.
3. Buka file `supabase/migrations/202612170001_mjb_schema.sql` di GitHub, salin seluruh SQL, tempel ke SQL Editor, lalu tekan **Run**.
4. Ulangi langkah yang sama untuk `supabase/migrations/202612170002_mjb_sample_products.sql` agar contoh barang awal muncul jika tabel produk masih kosong.

## 2. Buat akun admin
1. Di Supabase, buka **Authentication** → **Users** → **Add user**.
2. Buat akun dengan email dan password milik pengelola MJB.
3. Setelah akun dibuat, buka **SQL Editor** dan jalankan query berikut, ganti email dengan email admin yang baru dibuat:

```sql
insert into public.profiles(user_id, full_name, role)
select id, 'Admin MJB', 'admin'
from auth.users
where email = 'EMAIL_ADMIN_ANDA'
on conflict (user_id)
do update set role = 'admin', full_name = excluded.full_name;
```

Jangan gunakan PIN lama. Login admin di website memakai email dan password akun Supabase Auth tersebut.

## 3. Terapkan perubahan website
Perubahan website ada di branch `integrasi-supabase-mjb` dan diajukan melalui Pull Request. Periksa lalu merge Pull Request ke `main`. Jika GitHub Pages sudah mengarah ke branch `main`, website akan diperbarui setelah proses deploy selesai.

## 4. Fitur yang terhubung
- Produk: baca katalog publik, tambah/edit/nonaktifkan produk oleh admin.
- Foto produk: upload ke Supabase Storage (JPG/PNG/WebP maksimal 5 MB).
- Pelanggan dan pesanan: checkout menyimpan data ke database sebelum membuka WhatsApp.
- Laporan: admin dapat membuka laporan penjualan harian 14 hari terakhir.

## Keamanan
- Publishable Key berada di kode browser dan memang boleh dipublikasikan.
- Jangan pernah memasukkan Secret Key atau Service Role Key ke website.
- RLS membatasi pengelolaan data produk, pelanggan, pesanan, dan foto hanya untuk akun yang memiliki profil role `admin` atau `staff`.
- Pastikan akun admin dibuat dan profilnya diberi role sebelum mencoba login.

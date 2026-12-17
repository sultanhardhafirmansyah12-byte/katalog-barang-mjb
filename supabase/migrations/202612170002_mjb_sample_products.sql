-- Optional initial catalog products. This runs only when the products table is empty.
insert into public.products(name,code,category_name,price,emoji)
select v.name,v.code,v.category_name,v.price,v.emoji
from (values
 ('Kran Air PVC','5457','Kran & Plumbing',15000,'🚰'),
 ('Stop Kran Singel','5456','Kran & Plumbing',18000,'🚰'),
 ('Kran Cebok Chrome','5458','Kran & Plumbing',25000,'🚿'),
 ('Mesin Gerinda 4 inci','5166','Mesin & Listrik',250000,'⚙️'),
 ('Amplas Lembar','5468','Perkakas Tangan',2500,'🧰'),
 ('Mesin Serut Kayu','RPL82-4A','Mesin & Listrik',450000,'🪚'),
 ('Blencong','5451','Perkakas Tangan',35000,'🔨'),
 ('Mata Potong 4 inci','5227','Mesin & Listrik',12000,'⚙️')
) as v(name,code,category_name,price,emoji)
where not exists (select 1 from public.products);

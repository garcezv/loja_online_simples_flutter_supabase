-- =============================================================
-- BANCO DE DADOS: Loja Online Simples - Flutter + Supabase
-- Plataforma: supabase.com / PostgreSQL
-- Objetivo didático: produtos, carrinho, checkout e pedidos.
-- Como usar:
-- 1) Acesse Supabase > SQL Editor.
-- 2) Cole este script inteiro.
-- 3) Clique em Run.
-- 4) No Flutter, configure SUPABASE_URL e SUPABASE_ANON_KEY.
-- =============================================================

-- Extensão usada para gerar UUIDs.
create extension if not exists pgcrypto;

-- Limpeza para permitir reexecutar o script durante a aula.
drop table if exists public.order_items cascade;
drop table if exists public.orders cascade;
drop table if exists public.cart_items cascade;
drop table if exists public.carts cascade;
drop table if exists public.products cascade;
drop function if exists public.set_updated_at() cascade;

-- Função simples para atualizar automaticamente o campo updated_at.
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- Tabela de produtos da loja.
create table public.products (
  id text primary key,
  name text not null,
  price numeric(10,2) not null check (price >= 0),
  stock integer not null default 0 check (stock >= 0),
  icon text not null default 'shopping_bag',
  short_description text not null,
  long_description text not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger trg_products_updated_at
before update on public.products
for each row execute function public.set_updated_at();

-- Carrinho identificado por session_id gerado pelo app.
-- Para simplificar a atividade inicial, não exigimos login.
create table public.carts (
  id uuid primary key default gen_random_uuid(),
  session_id text not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger trg_carts_updated_at
before update on public.carts
for each row execute function public.set_updated_at();

-- Itens do carrinho.
create table public.cart_items (
  cart_id uuid not null references public.carts(id) on delete cascade,
  product_id text not null references public.products(id),
  quantity integer not null check (quantity >= 1),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (cart_id, product_id)
);

create trigger trg_cart_items_updated_at
before update on public.cart_items
for each row execute function public.set_updated_at();

-- Pedidos finalizados.
create table public.orders (
  id uuid primary key default gen_random_uuid(),
  confirmation_number text not null unique,
  session_id text not null,
  customer_name text not null,
  customer_email text not null,
  billing_address text not null,
  billing_city text not null,
  billing_state text not null,
  billing_zip text not null,
  shipping_address text not null,
  shipping_city text not null,
  shipping_state text not null,
  shipping_zip text not null,
  subtotal numeric(10,2) not null check (subtotal >= 0),
  shipping numeric(10,2) not null check (shipping >= 0),
  taxes numeric(10,2) not null check (taxes >= 0),
  total numeric(10,2) not null check (total >= 0),
  status text not null default 'confirmed' check (status in ('confirmed', 'cancelled')),
  created_at timestamptz not null default now()
);

-- Itens do pedido como fotografia do momento da compra.
-- Mesmo que o preço do produto mude depois, o pedido preserva o valor comprado.
create table public.order_items (
  id bigserial primary key,
  order_id uuid not null references public.orders(id) on delete cascade,
  product_id text not null references public.products(id),
  product_name text not null,
  unit_price numeric(10,2) not null check (unit_price >= 0),
  quantity integer not null check (quantity >= 1),
  subtotal numeric(10,2) not null check (subtotal >= 0),
  created_at timestamptz not null default now()
);

-- Índices úteis para consultas frequentes.
create index idx_products_active on public.products(is_active);
create index idx_carts_session_id on public.carts(session_id);
create index idx_orders_session_id on public.orders(session_id);
create index idx_order_items_order_id on public.order_items(order_id);

-- Dados iniciais para a atividade.
insert into public.products
  (id, name, price, stock, icon, short_description, long_description, is_active)
values
  ('FONE-BT-001', 'Fone Bluetooth', 199.90, 28, 'headphones',
   'Som de alta qualidade com conexão estável.',
   'Fone de ouvido Bluetooth com bateria de longa duração, áudio estéreo, microfone integrado e conexão estável para estudos, chamadas e entretenimento.', true),
  ('SMART-FIT-002', 'Smartwatch Fit X', 299.90, 15, 'watch',
   'Monitoramento de saúde e notificações no pulso.',
   'Relógio inteligente com monitoramento de frequência cardíaca, notificações, bateria de longa duração, resistência à água e recursos para acompanhar atividades físicas.', true),
  ('SOUND-BOX-003', 'Caixa de Som', 149.90, 32, 'speaker',
   'Potência e graves para qualquer ocasião.',
   'Caixa de som portátil com conexão Bluetooth, excelente autonomia de bateria e áudio potente para uso em casa, eventos e atividades escolares.', true),
  ('MOUSE-GMR-004', 'Mouse Gamer', 129.90, 40, 'mouse',
   'Alta precisão e iluminação RGB.',
   'Mouse gamer com sensor de alta precisão, botões programáveis, design ergonômico e iluminação RGB para melhorar a experiência em jogos e produtividade.', true),
  ('TECLADO-005', 'Teclado Mecânico', 259.90, 18, 'keyboard',
   'Teclas mecânicas com resposta rápida.',
   'Teclado mecânico compacto com iluminação, switches de resposta rápida e construção resistente para programação, jogos e digitação diária.', true)
on conflict (id) do update set
  name = excluded.name,
  price = excluded.price,
  stock = excluded.stock,
  icon = excluded.icon,
  short_description = excluded.short_description,
  long_description = excluded.long_description,
  is_active = excluded.is_active,
  updated_at = now();

-- Row Level Security.
alter table public.products enable row level security;
alter table public.carts enable row level security;
alter table public.cart_items enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;

-- IMPORTANTE PARA A AULA:
-- Estas políticas permitem uso público com a anon key, adequado para um protótipo didático.
-- Em produção, substitua por autenticação real e políticas vinculadas a auth.uid().
create policy "products_select_public" on public.products
for select to anon, authenticated
using (is_active = true);

create policy "carts_select_public_demo" on public.carts
for select to anon, authenticated
using (true);

create policy "carts_insert_public_demo" on public.carts
for insert to anon, authenticated
with check (true);

create policy "carts_update_public_demo" on public.carts
for update to anon, authenticated
using (true)
with check (true);

create policy "cart_items_select_public_demo" on public.cart_items
for select to anon, authenticated
using (true);

create policy "cart_items_insert_public_demo" on public.cart_items
for insert to anon, authenticated
with check (true);

create policy "cart_items_update_public_demo" on public.cart_items
for update to anon, authenticated
using (true)
with check (true);

create policy "cart_items_delete_public_demo" on public.cart_items
for delete to anon, authenticated
using (true);

create policy "orders_select_public_demo" on public.orders
for select to anon, authenticated
using (true);

create policy "orders_insert_public_demo" on public.orders
for insert to anon, authenticated
with check (true);

create policy "order_items_select_public_demo" on public.order_items
for select to anon, authenticated
using (true);

create policy "order_items_insert_public_demo" on public.order_items
for insert to anon, authenticated
with check (true);

-- Permissões para a API REST/PostgREST do Supabase.
grant usage on schema public to anon, authenticated;
grant select on public.products to anon, authenticated;
grant select, insert, update, delete on public.carts to anon, authenticated;
grant select, insert, update, delete on public.cart_items to anon, authenticated;
grant select, insert on public.orders to anon, authenticated;
grant select, insert on public.order_items to anon, authenticated;
grant usage, select on sequence public.order_items_id_seq to anon, authenticated;

-- Consulta de conferência após executar o script:
-- select * from public.products order by name;

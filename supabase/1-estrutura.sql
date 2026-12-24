-- GEPAD · banco do app (Supabase). Cole tudo no SQL Editor e clique em Run.
-- Sem login não se lê nada. Só entra quem estiver na tabela "acessos".

create table if not exists public.acessos (
  email text primary key check (email = lower(email)),
  papel text not null check (papel in ('admin','pos','membro')),
  membro_id text            -- id da ficha do membro no app (para editar a própria ficha)
);

create table if not exists public.itens (
  id text primary key,
  tipo text not null check (tipo in ('members','projects','tasks','minutes','equipment','usage','bookings','meeting')),
  dados jsonb not null default '{}'::jsonb,
  u bigint not null default 0,                 -- hora da última alteração (ms), usada na mesclagem
  apagado boolean not null default false,
  alterado_por text default (auth.jwt() ->> 'email'),
  alterado_em timestamptz not null default now()
);

-- papel de quem está logado (null = não cadastrado)
create or replace function public.papel() returns text
language sql stable security definer set search_path = public as $$
  select papel from public.acessos where email = lower(auth.jwt() ->> 'email')
$$;
create or replace function public.meu_membro() returns text
language sql stable security definer set search_path = public as $$
  select membro_id from public.acessos where email = lower(auth.jwt() ->> 'email')
$$;

-- registra quem alterou, sem confiar no que o aparelho manda
create or replace function public.carimbo() returns trigger language plpgsql as $$
begin
  new.alterado_por := auth.jwt() ->> 'email';
  new.alterado_em := now();
  if tg_op = 'UPDATE' then new.tipo := old.tipo; end if;   -- ninguém muda o tipo de um item
  return new;
end $$;
drop trigger if exists itens_carimbo on public.itens;
create trigger itens_carimbo before insert or update on public.itens for each row execute function public.carimbo();

alter table public.acessos enable row level security;
alter table public.itens enable row level security;
revoke all on public.acessos, public.itens from anon;
grant select, insert, update on public.itens to authenticated;
grant select, insert, update, delete on public.acessos to authenticated;

drop policy if exists "ver o proprio acesso" on public.acessos;
create policy "ver o proprio acesso" on public.acessos for select to authenticated
  using (email = lower(auth.jwt() ->> 'email') or public.papel() = 'admin');
drop policy if exists "admin gerencia acessos" on public.acessos;
create policy "admin gerencia acessos" on public.acessos for all to authenticated
  using (public.papel() = 'admin') with check (public.papel() = 'admin');

-- leitura: qualquer cadastrado; projetos só a pós e o admin
drop policy if exists "ler" on public.itens;
create policy "ler" on public.itens for select to authenticated
  using (public.papel() is not null and (tipo <> 'projects' or public.papel() in ('admin','pos')));

-- escrita: admin e pós em tudo; membro só uso de equipamento, reservas e a própria ficha
drop policy if exists "criar" on public.itens;
create policy "criar" on public.itens for insert to authenticated
  with check (public.papel() in ('admin','pos') or (public.papel() = 'membro' and tipo in ('usage','bookings')));
drop policy if exists "alterar" on public.itens;
create policy "alterar" on public.itens for update to authenticated
  using (public.papel() in ('admin','pos')
     or (public.papel() = 'membro' and (tipo in ('usage','bookings') or (tipo = 'members' and id = public.meu_membro()))))
  with check (public.papel() in ('admin','pos')
     or (public.papel() = 'membro' and (tipo in ('usage','bookings') or (tipo = 'members' and id = public.meu_membro()))));
-- nada é apagado de verdade: o app marca "apagado"

-- GEPAD · novas permissões dos membros (24/12). Cole tudo no SQL Editor e clique em Run. Pode rodar mais de uma vez.
-- Membro: vê projetos; cria, edita e apaga tarefas, reuniões (atas, frequência, dia e hora) e cadastro de equipamentos;
-- registra saídas e devoluções de qualquer um; reservas só as próprias. Pós e admin continuam podendo tudo.

-- dono da reserva: gravado pelo banco na criação e nunca muda numa edição
alter table public.itens add column if not exists criado_por text;
create or replace function public.carimbo() returns trigger language plpgsql as $$
begin
  new.alterado_por := auth.jwt() ->> 'email';
  new.alterado_em := now();
  if tg_op = 'UPDATE' then
    new.tipo := old.tipo;               -- ninguém muda o tipo de um item
    new.criado_por := old.criado_por;   -- nem o dono
  else
    new.criado_por := lower(auth.jwt() ->> 'email');
  end if;
  return new;
end $$;

drop policy if exists "ler" on public.itens;
create policy "ler" on public.itens for select to authenticated
  using (public.papel() is not null);

drop policy if exists "criar" on public.itens;
create policy "criar" on public.itens for insert to authenticated
  with check (public.papel() in ('admin','pos')
     or (public.papel() = 'membro' and tipo in ('tasks','minutes','meeting','equipment','usage','bookings')));

drop policy if exists "alterar" on public.itens;
create policy "alterar" on public.itens for update to authenticated
  using (public.papel() in ('admin','pos')
     or (public.papel() = 'membro' and (tipo in ('tasks','minutes','meeting','equipment','usage')
        or (tipo = 'bookings' and criado_por = lower(auth.jwt() ->> 'email'))
        or (tipo = 'members' and id = public.meu_membro()))))
  with check (public.papel() in ('admin','pos')
     or (public.papel() = 'membro' and (tipo in ('tasks','minutes','meeting','equipment','usage')
        or (tipo = 'bookings' and criado_por = lower(auth.jwt() ->> 'email'))
        or (tipo = 'members' and id = public.meu_membro()))));
-- nada é apagado de verdade: o app marca "apagado". As reservas da planilha não têm dono: só pós e admin as alteram.

-- GEPAD · saída e entrega de equipamentos pelo QR Code, sem login. Cole tudo no SQL Editor e clique em Run. Pode rodar mais de uma vez.
-- A página pública (…/GEPAD/registro/) só chama as três funções abaixo. Elas conferem a chave que vai dentro do QR Code
-- e não devolvem nenhum dado de pessoas: só nome do equipamento, se está em uso e desde quando.
-- Trocar a chave (invalida o QR Code impresso): update public.codigos set codigo = 'nova-chave' where papel = 'qr';

-- (a chave do QR Code é criada à parte, fora do repositório)

create or replace function public.qr_ok(k text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.codigos where papel = 'qr' and codigo = k)
$$;
revoke all on function public.qr_ok(text) from public, anon, authenticated;

-- lista dos equipamentos: nome, usos (tanques), manutenção e a saída em aberto (só id e data)
create or replace function public.qr_equipamentos(k text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
begin
  if not public.qr_ok(k) then perform pg_sleep(1); return null; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', e.id, 'name', e.dados->>'name', 'opts', coalesce(e.dados->>'opts', ''), 'maint', coalesce(e.dados->>'maint', '') = 'true',
      'uso', (select jsonb_build_object('id', u.id, 'out', u.dados->>'out') from public.itens u
              where u.tipo = 'usage' and not u.apagado and u.dados->>'eq' = e.id and coalesce(u.dados->>'in', '') = ''
              order by u.dados->>'out' desc limit 1))
    order by e.dados->>'name') from public.itens e where e.tipo = 'equipment' and not e.apagado), '[]'::jsonb);
end $$;

-- saída: um registro por equipamento, igual ao app. p_itens = [{"eq":"eq05","mode":"Tanque de líquidos"}, …]
create or replace function public.qr_saida(k text, p_itens jsonb, p_exp text, p_prof text, p_who text, p_local text default '') returns text
language plpgsql volatile security definer set search_path = public as $$
declare
  x jsonb; e record; v_id text; v_prof text; v_who text;
  agora bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  hoje text := to_char((now() at time zone 'America/Sao_Paulo')::date, 'YYYY-MM-DD');
begin
  if not public.qr_ok(k) then perform pg_sleep(1); return 'chave_invalida'; end if;
  p_exp := left(trim(coalesce(p_exp, '')), 200); p_prof := left(trim(coalesce(p_prof, '')), 120);
  p_who := left(trim(coalesce(p_who, '')), 120); p_local := left(trim(coalesce(p_local, '')), 200);
  if p_exp = '' or p_prof = '' or p_who = '' or jsonb_typeof(p_itens) is distinct from 'array'
     or jsonb_array_length(p_itens) not between 1 and 20
     or (select count(distinct v->>'eq') from jsonb_array_elements(p_itens) v) <> jsonb_array_length(p_itens) then return 'faltou'; end if;
  -- nome igual ao de um membro cadastrado: grava o id, como o app faz
  v_prof := coalesce((select id from public.itens where tipo = 'members' and not apagado and lower(dados->>'name') = lower(p_prof) limit 1), p_prof);
  v_who  := coalesce((select id from public.itens where tipo = 'members' and not apagado and lower(dados->>'name') = lower(p_who) limit 1), p_who);
  -- confere tudo antes de gravar qualquer coisa
  for x in select * from jsonb_array_elements(p_itens) loop
    select id, dados into e from public.itens where tipo = 'equipment' and not apagado and id = x->>'eq';
    if not found or (e.dados->>'maint') = 'true' then return 'indisponivel'; end if;
    if exists (select 1 from public.itens u where u.tipo = 'usage' and not u.apagado and u.dados->>'eq' = e.id and coalesce(u.dados->>'in', '') = '') then return 'em_uso'; end if;
    if coalesce(e.dados->>'opts', '') <> '' and coalesce(x->>'mode', '') not in (select trim(o) from unnest(string_to_array(e.dados->>'opts', ',')) o) then return 'faltou_uso'; end if;
  end loop;
  for x in select * from jsonb_array_elements(p_itens) loop
    v_id := 'qr' || substr(md5(random()::text || clock_timestamp()::text), 1, 12);
    insert into public.itens (id, tipo, dados, u) values (v_id, 'usage', jsonb_build_object(
      'id', v_id, 'u', agora, 'eq', x->>'eq', 'mode', case when coalesce(x->>'mode', '') = '' then '' else left(x->>'mode', 80) end,
      'exp', p_exp, 'prof', v_prof, 'who', v_who, 'out', hoje, 'in', '', 'purpose', p_local, 'issue', '', 'notes', '', 'via', 'QR Code'), agora);
  end loop;
  return 'ok';
end $$;

-- entrega: só fecha uma saída em aberto; a pergunta de problema é obrigatória e, com "Sim", a descrição também
create or replace function public.qr_entrega(k text, p_uso text, p_issue text, p_notes text default '') returns text
language plpgsql volatile security definer set search_path = public as $$
declare
  agora bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  hoje text := to_char((now() at time zone 'America/Sao_Paulo')::date, 'YYYY-MM-DD');
begin
  if not public.qr_ok(k) then perform pg_sleep(1); return 'chave_invalida'; end if;
  p_notes := left(trim(coalesce(p_notes, '')), 1000);
  if p_issue is null or p_issue not in ('Não', 'Sim') then return 'faltou'; end if;
  if p_issue = 'Sim' and p_notes = '' then return 'faltou_descricao'; end if;
  update public.itens set u = agora, dados = dados || jsonb_build_object('u', agora, 'in', hoje, 'issue', p_issue, 'via_entrega', 'QR Code',
      'notes', case when coalesce(dados->>'notes', '') = '' then p_notes when p_notes = '' then dados->>'notes' else (dados->>'notes') || ' · ' || p_notes end)
    where id = p_uso and tipo = 'usage' and not apagado and coalesce(dados->>'in', '') = '';
  if not found then return 'nao_encontrado'; end if;
  return 'ok';
end $$;

revoke all on function public.qr_equipamentos(text), public.qr_saida(text, jsonb, text, text, text, text), public.qr_entrega(text, text, text, text) from public;
grant execute on function public.qr_equipamentos(text), public.qr_saida(text, jsonb, text, text, text, text), public.qr_entrega(text, text, text, text) to anon, authenticated;

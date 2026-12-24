-- GEPAD · primeiro acesso: a pessoa define a própria senha.
-- Basta o e-mail estar em "acessos". No app, em "Primeiro acesso", ela digita o e-mail, o código do núcleo e a senha nova.
-- Os códigos ficam só no banco (tabela public.codigos), nunca neste repositório. O admin não usa código: já tem conta.
-- Para trocar um código: update public.codigos set codigo = 'novo' where papel = 'membro';
-- Esqueci a senha: o admin libera um novo primeiro acesso no SQL Editor:
--   select public.liberar_primeiro_acesso('email@estudante.ufla.br');
-- Pode rodar este arquivo de novo sem problema, em qualquer estado (com ou sem os arquivos 3 anteriores).

create table if not exists public.codigos (papel text primary key, codigo text not null);
alter table public.codigos enable row level security;          -- sem regras: ninguém lê pela internet
revoke all on public.codigos from anon, authenticated;

create or replace function public.primeiro_acesso(p_email text, p_codigo text, p_senha text) returns text
language plpgsql security definer set search_path = public, extensions, auth as $$
declare
  v_email text := lower(trim(p_email));
  v_papel text;
  v_user auth.users%rowtype;
  v_id uuid;
begin
  if length(coalesce(p_senha, '')) < 8 then return 'senha_curta'; end if;
  select papel into v_papel from public.acessos where email = v_email;
  -- e-mail fora da lista e código errado dão a mesma resposta, para não revelar quem é membro
  if v_papel is null or not exists (select 1 from public.codigos where papel = v_papel and codigo = p_codigo) then
    perform pg_sleep(1);   -- atrasa tentativas em série
    return 'nao_confere';
  end if;
  select * into v_user from auth.users where lower(email) = v_email;
  if found then
    if v_user.last_sign_in_at is not null then return 'ja_ativo'; end if;   -- conta já usada: só o admin redefine
    update auth.users set encrypted_password = crypt(p_senha, gen_salt('bf')), email_confirmed_at = coalesce(email_confirmed_at, now()), updated_at = now()
      where id = v_user.id;
    return 'ok';
  end if;
  v_id := gen_random_uuid();
  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                          confirmation_token, recovery_token, email_change_token_new, email_change)
  values ('00000000-0000-0000-0000-000000000000', v_id, 'authenticated', 'authenticated', v_email,
          crypt(p_senha, gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}', '{}', now(), now(), '', '', '', '');
  insert into auth.identities (id, user_id, provider_id, provider, identity_data, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), v_id, v_id::text, 'email', jsonb_build_object('sub', v_id::text, 'email', v_email, 'email_verified', true), now(), now(), now());
  return 'ok';
end $$;
revoke all on function public.primeiro_acesso(text, text, text) from public;
grant execute on function public.primeiro_acesso(text, text, text) to anon, authenticated;

-- libera um novo primeiro acesso (esqueci a senha): só o SQL Editor ou um admin logado pode usar
create or replace function public.liberar_primeiro_acesso(p_email text) returns text
language plpgsql security definer set search_path = public, extensions, auth as $$
begin
  if auth.jwt() ->> 'email' is not null and public.papel() is distinct from 'admin' then return 'sem_permissao'; end if;
  update auth.users set last_sign_in_at = null, encrypted_password = crypt(encode(gen_random_bytes(24), 'hex'), gen_salt('bf'))
    where lower(email) = lower(trim(p_email));
  return case when found then 'liberado' else 'sem_conta: a pessoa ainda não fez o primeiro acesso' end;
end $$;
revoke all on function public.liberar_primeiro_acesso(text) from public, anon;
grant execute on function public.liberar_primeiro_acesso(text) to authenticated;

-- a versão por e-mail foi descartada
drop function if exists public.email_liberado(text);

-- se o arquivo 3-criar-logins foi rodado: tira a senha comum de quem ainda não entrou (cada um define a sua no primeiro acesso)
update auth.users set encrypted_password = extensions.crypt(encode(extensions.gen_random_bytes(24), 'hex'), extensions.gen_salt('bf'))
  where last_sign_in_at is null and lower(email) in (select email from public.acessos);

-- GEPAD · primeiro acesso e "esqueci a senha" por código enviado ao e-mail.
-- Basta o e-mail estar em "acessos". No app, em "Primeiro acesso ou esqueci a senha", a pessoa recebe um código no e-mail e define a senha.
-- Pode rodar de novo sem problema.

-- o app pergunta se o e-mail está liberado antes de pedir o envio do código (evita mandar e-mail para quem não é do núcleo)
create or replace function public.email_liberado(p_email text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.acessos where email = lower(trim(p_email)))
$$;
revoke all on function public.email_liberado(text) from public;
grant execute on function public.email_liberado(text) to anon, authenticated;

-- se o arquivo 3-criar-logins foi rodado: tira a senha comum ("gepad"/"gepadpos") de quem ainda não entrou.
-- Essas contas continuam existindo; cada pessoa define a própria senha pelo código no e-mail.
update auth.users set encrypted_password = extensions.crypt(encode(extensions.gen_random_bytes(24), 'hex'), extensions.gen_salt('bf'))
  where last_sign_in_at is null and lower(email) in (select email from public.acessos);

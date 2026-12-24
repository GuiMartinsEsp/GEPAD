# GEPAD

App de gestão do GEPAD (Grupo de Estudos e Pesquisa em Agricultura Digital, UFLA), em PWA: membros, projetos, tarefas, reuniões e registro de uso dos equipamentos.

Versão com login por e-mail e senha. O app é este `index.html`; os dados ficam no banco Supabase do núcleo, protegidos por regras (RLS). Sem login, ninguém lê nada. Só entra quem está na tabela `acessos`.

- `sb-config.js`: endereço e chave pública do projeto Supabase.
- `supabase/1-estrutura.sql`: tabelas e regras. Cole no SQL Editor do Supabase.
- Níveis: `admin` (tudo, inclusive cadastrar acessos), `pos` (tudo, menos acessos), `membro` (lê tudo menos Projetos; registra uso e reservas de equipamentos e edita a própria ficha).

Voltar à versão antiga (chave do GitHub): o ramo `versao-antiga-com-chave` guarda o estado anterior.

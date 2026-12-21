# GEPAD

App de gestão do GEPAD (Grupo de Estudos e Pesquisa em Agricultura Digital, UFLA), em PWA: painel, membros, projetos, tarefas, reuniões e registro de uso dos equipamentos. Abra pelo GitHub Pages e use "Adicionar à Tela de Início" no celular.

- O código do app fica aqui e é público. Os dados não ficam aqui: ficam no Firebase (Firestore) e só aparecem depois do login.
- Login com e-mail e senha (Firebase Authentication). Cada pessoa confirma o e-mail no primeiro acesso, e só entra quem o administrador liberou.
- Níveis de acesso: Administrador, Pós-graduação e Membro. A aba Projetos é só da pós-graduação. Quem garante isso são as regras em `firestore.rules`, coladas no console do Firebase (Firestore → Regras).
- `firebase-config.js`: configuração pública do projeto Firebase.
- Para atualizar o app, substitua `index.html`: os aparelhos pegam a versão nova na próxima vez que abrirem com internet.

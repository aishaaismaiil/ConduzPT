# Lista para o Gemini (ConduzPT)

Como usar: copia o texto entre aspas para o Gemini (gemini.google.com), descarrega a imagem e
dá-lhe o nome indicado. Se a imagem sair má, pede "outra versão" ou acrescenta o que falta.

- **Texturas e interior do carro (partes A e D):** envia-me as imagens (Google Drive) e eu ponho-as no jogo.
- **Objetos (partes B e C):** primeiro passam por um site de "imagem para 3D" (Hunyuan3D, Meshy ou Tripo,
  ver MODELOS_LEIA-ME.md) e ficam um ficheiro .glb.

Em todas as texturas, junta SEMPRE no fim do pedido:
"Textura plana vista de frente, sem perspetiva, sem sombras fortes, sem pessoas, sem texto,
contínua sem costuras (seamless), alta resolução, quadrada."

## A. Texturas (o que mais muda o aspeto e quase não pesa)
| # | Nome do ficheiro | Texto para o Gemini |
|---|---|---|
| A1 | calcada_lisboa.jpg | "Calçada portuguesa de Lisboa vista de cima: pequenas pedras de calcário branco irregulares com juntas finas, ligeiramente gastas." |
| A2 | calcada_ondas.jpg | "Calçada portuguesa vista de cima com padrão de ondas em pedra branca e basalto preto, como no Rossio." |
| A3 | fachada_pombalina.jpg | "Fachada de um prédio pombalino da Baixa de Lisboa, um andar e duas janelas, reboco amarelo-ocre, janelas de guilhotina de madeira com molduras de pedra lioz, varanda de ferro forjado." |
| A4 | fachada_azulejo.jpg | "Fachada de prédio antigo de Lisboa coberta de azulejos azuis e brancos com padrão geométrico, um andar com duas janelas de madeira verde." |
| A5 | fachada_anos70.jpg | "Fachada de prédio de habitação dos anos 70 em Lisboa (Olivais/Chelas), um andar com duas janelas de alumínio e estores de plástico, marquise, reboco bege um pouco sujo." |
| A6 | azulejo_verde.jpg | "Azulejos portugueses verdes com relevo, padrão repetido, ligeiramente brilhantes." |
| A7 | porta_lisboa.jpg | "Porta de entrada de prédio antigo de Lisboa em madeira pintada de verde escuro, com bandeira de vidro em cima e moldura de pedra." (esta não precisa de ser seamless) |
| A8 | telhado_lisboa.jpg | "Telhado de telha de barro portuguesa vista de cima, telhas laranja gastas com algum musgo." |

## B. Objetos típicos de Lisboa (imagem -> 3D -> .glb)
Junta no fim: "Objeto isolado, fundo branco liso, vista de três quartos, estilo realista, sem texto à volta."
| # | Nome do .glb | Texto para o Gemini | Onde fica |
|---|---|---|---|
| B1 | quiosque.glb | "Quiosque de jornais antigo de Lisboa em ferro pintado de verde escuro, telhado em cúpula." | pasta objetos (já funciona) |
| B2 | candeeiro.glb | "Candeeiro de rua antigo de Lisboa em ferro preto com braço curvo e lanterna de vidro." | pasta objetos (substitui os candeeiros) |
| B3 | floreira.glb | "Floreira de rua retangular em pedra clara com flores vermelhas e verdes." | pasta objetos (já funciona) |
| B4 | banco.glb | "Banco de jardim de Lisboa com ripas de madeira e pés de ferro preto." | pasta objetos (já funciona) |
| B5 | esplanada.glb | "Mesa redonda de esplanada de café em metal com duas cadeiras e um guarda-sol fechado." | pasta objetos (já funciona) |
| B6 | sinal_metro.glb | "Poste do Metro de Lisboa com o sinal M vermelho num cubo branco." | envia-me (preciso de o pôr nas entradas do Metro) |
| B7 | paragem.glb | "Paragem de autocarro moderna de Lisboa com abrigo de vidro e banco." | envia-me |

Na pasta objetos o nome tem de conter a palavra (quiosque, candeeiro, floreira, banco, esplanada).
Se aparecer virado ao contrário, junta "inverter" ao nome.

## C. Carros do trânsito (experiência)
Junta no fim: "Objeto isolado, fundo branco liso, vista de três quartos de frente, realista, sem matrícula, sem logótipos."
| # | Nome do .glb | Texto para o Gemini |
|---|---|---|
| C1 | carro_ia_branco.glb | "Carro utilitário europeu genérico de 5 portas, cor branca, estilo dos anos 2015." |
| C2 | carro_ia_cinzento.glb | "Carrinha familiar europeia genérica, cor cinzento-escuro." |
| C3 | carro_ia_taxi.glb | "Táxi de Lisboa: carro sedan preto com tejadilho verde-claro." |
Vão para a pasta carros. Avisos: as rodas ficam "coladas" (não giram), os vidros não são transparentes e
de perto nota-se. Para o trânsito, visto ao longe, pode servir. Para o TEU carro (meu_carro), o Sketchfab
é muito melhor.

## D. Interior do carro (truque 2D, envia-me as imagens)
O interior em 3D por IA não resulta. O truque é uma IMAGEM do interior por cima do ecrã, com o
para-brisas "recortado" (eu recorto o verde). O volante vai numa imagem à parte, para poder rodar.
| # | Nome do ficheiro | Texto para o Gemini |
|---|---|---|
| D1 | interior_carro.png | "Vista do lugar do condutor de um carro europeu moderno, volante à esquerda, tablier preto com ecrã pequeno, pilares e tejadilho cinzentos. O para-brisas e os vidros laterais são totalmente verde liso puro (#00FF00), sem nada lá fora. Sem volante. Fotorrealista, formato 16:9." |
| D2 | volante.png | "Volante de carro moderno preto com três raios e emblema liso sem marca, visto de frente, centrado, sobre fundo verde liso puro (#00FF00). Fotorrealista." |

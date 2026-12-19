# Como capturar uma cena para o Spirula Studio

**Versão curta:** fotografe um objeto imóvel sob luz uniforme de ângulos com sobreposição, monte um conjunto de dados no Spirula Studio, ajuste a contagem de splats e o detalhe de cor ao objeto e à placa de vídeo, e mantenha **Exibir > Ativar 3D** marcado em uma tela 3D.

O Spirula Studio transforma fotos ou vídeos em um splat gaussiano 3D, feito de milhares de minúsculas elipses suaves e coloridas ("splats") que se misturam a partir de qualquer ângulo.
Luz estável, foco nítido e movimento calmo importam mais do que equipamento caro.
Para praticar antes, abra **Arquivo > Abrir um exemplo... > Preparar o treinamento com 16 imagens**.

## O que você precisa

Use um celular ou uma câmera que permita travar exposição e foco, um objeto imóvel e o Spirula Studio em um computador com placa de vídeo compatível.
O próprio Spirula Studio faz a extração, o alinhamento das câmeras, o mascaramento e o treinamento, então nenhuma outra ferramenta é necessária.
Comece com um único objeto com textura, como um vaso de planta ou um banco de praça, antes de tentar capturar um cômodo inteiro.

## Luz, lente e obturador

Fotografe sob luz suave e uniforme, como em um dia nublado ou com iluminação interna difusa.
Sol direto cria sombras que mudam de lugar e reflexos fortes que viram manchas nebulosas.
Trave manualmente o balanço de branco, o ISO e a exposição sempre que possível para manter a cor e o brilho estáveis.

Use uma velocidade rápida do obturador para manter os quadros nítidos, porque o borrão de movimento transforma bordas em névoa.
Evite lentes grande-angulares abaixo de cerca de 35 mm equivalentes em câmeras comuns, pois a forte distorção nas bordas atrapalha o alinhamento.
No celular, fique na lente principal sem usar zoom e dê um passo para trás (ou feche a abertura) para manter o objeto inteiro em foco.

## Movimento pela cena e cobertura

Caminhe ao redor do objeto em anéis com sobreposição na altura dos olhos, mais acima e mais abaixo.
Dê passos laterais em vez de girar no mesmo lugar, criando paralaxe (objetos próximos se deslocam mais do que os distantes) para que o Spirula Studio possa medir a profundidade.
Faça cada superfície aparecer sobreposta entre fotos vizinhas, mantendo sua sombra, passantes e plantas balançando fora do enquadramento.
Caminhe ao redor de objetos sobre uma mesa em vez de girá-los diante de um ambiente fixo; em uma base giratória, mascare o fundo antes do treinamento.

## Objetos foscos contra objetos brilhantes

Superfícies foscas e com textura (pedra, tijolo, casca de árvore, tecido, madeira) se alinham com facilidade porque sua cor permanece constante de qualquer ângulo.
Plástico brilhante, metal polido, vidro, espelhos e paredes lisas mudam de aparência conforme você se move, gerando menos pontos para o alinhamento.
Cubra bem as estruturas foscas próximas em torno das partes brilhantes para travar as câmeras; objetos brilhantes também precisam de menos splats no treinamento.

## Quantas imagens, e vídeo contra fotos

Fotografias trazem bordas mais nítidas do que vídeo, especialmente em rajadas nítidas com obturador rápido.
Não existe um número fixo ideal: o que importa é que cada superfície apareça em várias fotos vizinhas.
Para um único objeto, mais de cerca de 1.500 fotos não traz ganho, porque fotos quase idênticas atrasam o alinhamento e enchem a memória de vídeo sem acrescentar novos ângulos; descarte as fotos excedentes das rajadas antes de importar.

Vídeo funciona quando o tempo é curto, desde que você se mova devagar com velocidade rápida do obturador.
O Spirula Studio consegue escolher automaticamente o quadro mais nítido em cada pequena janela do vídeo.

## Levando as imagens para o Spirula Studio

1. Abra o Spirula Studio e clique em **Criar um conjunto de dados a partir de fotos ou vídeo…** (ou **Arquivo > Novo conjunto de dados…**).
2. Clique em **Adicionar fotos…** para uma pasta de fotos, ou **Adicionar um vídeo…** para clipes.
3. Para vídeo, corte as pontas tremidas na prévia com **Reproduzir**, **Pausar**, **Começar aqui** (`I`), **Terminar aqui** (`O`) e **Vídeo inteiro**, e defina a taxa ao lado de cada clipe (padrão `2` quadros por segundo, mostrado como `2 fps`; valores menores guardam menos quadros).
4. Para fotos, confira **Fotos para o conjunto de dados** (padrão **Copiar, recodificadas como JPEG**); escolha **Copiá-las** ou **Deixá-las onde estão** para pular a recodificação.
5. Escolha uma pasta de saída separada para o conjunto de dados com **Procurar…**.
6. Em **Configurações**, deixe **Qualidade** em **Alta (recomendada)**, **Câmera / lente** em **OpenCV**, **Compartilhamento de câmera** em **Uma câmera por pasta** e **Correspondência de imagens** em **Automático** para uma captura com lente única.
7. Marque **Ignorar quadros borrados** (padrão **Limiar de borrão** `8` pixels, mostrado como `8 px`) se as imagens parecerem pouco nítidas, e opcionalmente suba **Ignorar quadros parecidos** acima de `0` para descartar quadros quase iguais.
8. Para vídeo, você pode marcar **Adaptar a taxa ao movimento** para que curvas guardem mais quadros do que pausas; **Janela de nitidez** (padrão `3`; só aparece depois de abrir a seção **Avançado**) escolhe o quadro mais nítido de cada grupo.
9. Clique em **Criar o conjunto de dados** e aguarde a reconstrução terminar.
10. Confira **Quadros**, **Nitidez** (apenas em vídeo), **Pontos**, **Mapa de pareamento** e **Modelo** para ver um caminho de câmera suave, depois clique em **Abrir no treinador**.

## Treinando a cena

Confira a contagem de câmeras e pontos iniciais no topo da barra lateral do treinador (o resumo **Câmeras** e **pontos**).
Em **Predefinição**, **Uso geral (3dgs)** atende a maioria das cenas; para um único objeto centralizado, **Objeto centrado (centered-object)** reduz **Splats máximos** para `200000` e ativa o mascaramento de fundo quando existem máscaras.

Em **Opções básicas**, verifique a **Pasta de saída** (padrão: a pasta `outputs` do conjunto de dados) e, se quiser, digite um **Nome da execução** (se ficar vazio, a execução recebe o nome do conjunto de dados e o horário).
Deixe **Passos de treinamento** em `30000`, **Primitiva** em `3dgs`, **Correção de cor com grade bilateral** e **Correção de cor PPISP** marcadas (suavizando pequenas variações de exposição e cor), e **Correção de calibração** em `básica (basic)`.

Três configurações equilibram detalhe e memória de vídeo:

- **Splats máximos** (padrão `1000000`): limita o total de splats.
  Para objetos brilhantes (vidro, cromo, pintura envernizada), informe um limite menor próximo da sua contagem inicial de pontos (por exemplo, `100000` a `250000`) para que menos splats, e maiores, mantenham os reflexos lisos em vez de pontilhados.
  Para cenas foscas ricas em detalhes (folhagem, tijolo, pedra), mantenha `1000000` ou mais se houver memória suficiente.
- **Detalhe de cor (SH)** (padrão `3`, faixa de `0` a `4`): define o grau de harmônicos esféricos, que controla como cor e brilho variam conforme o ângulo de visão.
  Mantenha `3` para reflexos, reduza em direção a `0` em cenas foscas para economizar memória de vídeo e tamanho de arquivo, e evite `4`, pois muitos visualizadores não oferecem suporte.
- **Memória de vídeo e resolução**: acompanhe **Risco de falta de memória: baixo**, **Risco de falta de memória: médio** ou **Risco de falta de memória: alto** na barra de memória, e passe o ponteiro sobre ela para ver **Maiores economias no pico**.
  Quando o risco estiver médio ou alto, reduza **Resolução da imagem** de **original** para `1/2`, limite **Lado máximo da imagem** (padrão `0`, sem limite), ou diminua **Splats máximos** e **Detalhe de cor (SH)**.

Clique em **Iniciar o treinamento**.
Quando o treinamento termina, o Spirula Studio salva `<run>.ply` e `<run>.tar` automaticamente em uma pasta com o nome da execução dentro de **Pasta de saída**, sem etapa de exportação.

## Lendo o resultado e corrigindo geometria fraca

Gire a **Vista 3D** durante o treinamento, usando **ao vivo** para atualizações e **câmeras** para as posições das câmeras (ambos marcados por padrão) e **Redefinir a vista** para recentralizar; se a vista continuar vazia após o treinamento, mude **centro** para `mediana da nuvem de pontos` e clique novamente em **Redefinir a vista**.
Em **Métricas**, o gráfico abre por padrão em **PSNR** (clique com o botão direito para **SSIM**, **Perda** ou **Perda (log)**), e o resumo abaixo sempre imprime contagem de splats, PSNR, SSIM e perda.
Valores mais altos de PSNR e SSIM indicam maior fidelidade às suas fotos, embora pontuações altas nos ângulos das câmeras ainda possam esconder fiapos soltos ("resíduos flutuantes") visíveis fora do percurso.

Troque para **Imagens** para comparar **Foto** com **Renderização** usando **Imagens separadas** ou **Mistura**, com **Mapa de erro** marcado para que **Erro de detalhe** destaque as diferenças.
Se superfícies parecerem ocas, tortas ou ruidosas:

- Suba **Supressão de resíduos flutuantes** (padrão `desativado (off)`) para `suave (mild)` ou `moderada (moderate)`; guarde `forte (strong)` para ruído teimoso, pois pode suavizar detalhes finos.
- Na tela do conjunto de dados, marque **Estimar profundidade e normais** para **Mapas de normais** (direção da superfície) e opcionalmente **Mapas de profundidade** (distância da superfície) usando **Modelo de geometria** **MoGe-2 médio** (**Obter o modelo de geometria** uma vez), clique em **Atualizar o conjunto de dados** e treine novamente com **Usar os mapas de normais do conjunto de dados** (e opcionalmente **Usar os mapas de profundidade do conjunto de dados**) marcado.
- Abra **Editar a reconstrução** na tela do conjunto de dados se câmeras desgarradas saíram do trajeto.

## Vendo em 3D

Abra **Exibir** e verifique se **Ativar 3D** está marcado para ver a cena, ou qualquer `.ply` aberto por **Arquivo > Abrir um arquivo de splats…**, em 3D estereoscópico.
O Spirula Studio envia os dois olhos em lado a lado completo para a área de trabalho, então funciona em TVs e projetores 3D, headsets de VR, telas 3D sem óculos, qualquer monitor com óculos vermelho e ciano e um monitor 2D comum sem nenhuma mudança.
Com a opção marcada, **Largura de renderização por olho** (padrão `1024` pixels) aparece em **Exibir**; abra **Exibir > Configurações de tela** para definir o formato da tela 3D, a ordem dos olhos e os limites de profundidade.

## Indo além

- **Gravações em 360 graus:** escolha **Câmara 360 (360-camera)** (no treinador, **Câmera 360 (360-camera)**) em **Predefinição** nas duas telas, selecione **Vistas em perspectiva** ou **Panorama equirretangular** em **Desdobrar em (vídeo 360)** e mascare quem opera a câmera.
- **Mascarando objetos em movimento ou bases giratórias:** marque **Remover objetos em movimento ou indesejados** (com **Esconder as áreas mascaradas também da reconstrução** marcado), clique em **Obter o modelo**, teste com **Testar a máscara…**, corrija falhas em **Corrigir máscaras** (**Caneta** e **Propagar**) e escolha **Ignorar o que atrapalha** ou **Recortar o fundo** em **Modo de máscara**.
- **Pontos iniciais mais densos:** marque **Ativar reconstrução densa** (**Obter o modelo de correspondência densa** antes), depois escolha **Nuvem densa** em **Pontos iniciais**.
- **Pausando e retomando:** use **Pausar** para inspecionar, ou **Parar** e depois **Parar e salvar** para retomar mais tarde em **Arquivo > Retomar treinamento…**.

## Créditos

- Método de captura e treinamento adaptado com nossas próprias palavras a partir do vídeo de Andrey Lebrov: [Train Gaussian Splats LIKE A BOSS](https://www.youtube.com/watch?v=QW8ec3qquHA).
- Etapas próprias do Spirula Studio conferidas com o tutorial em três partes de Olli Huttunen: [Parte 1](https://www.youtube.com/watch?v=VeHQKk8t67o), [Parte 2](https://www.youtube.com/watch?v=iUB1Fcrrpeg), [Parte 3](https://www.youtube.com/watch?v=YavvhW2p7cI).
- O Spirula Studio é de autoria de Harry Chen (`harry7557558`), distribuído sob a GNU General Public License v3.0 (GPL-3.0).

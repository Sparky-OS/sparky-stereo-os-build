# Como capturar uma cena para o Spirula Studio

**Versão curta:** fotografe um objeto imóvel sob luz uniforme de ângulos com sobreposição, monte um conjunto de dados no Spirula Studio, ajuste a contagem de splats e o detalhe de cor ao objeto e à placa de vídeo, e mantenha **Exibir > Ativar 3D** marcado em uma tela 3D.

O Spirula Studio transforma fotos ou vídeos em um splat gaussiano 3D, feito de milhares de minúsculas elipses suaves e coloridas ("splats") que se misturam a partir de qualquer ângulo.
Luz estável, foco nítido e movimento calmo importam mais do que equipamento caro.
Para testar o fluxo de trabalho antes de fotografar sua própria cena, abra **Arquivo > Abrir um exemplo... > Preparar o treinamento com 16 imagens**.

![Seis quadros numerados ligados por setas: câmeras ao redor do objeto, fotos e vídeo indo para uma pasta, pontos esparsos e câmeras, elipses de splats com barra de progresso, três quadros de comparação com lupa e tela 3D lado a lado.](graphics/01-workflow-six-steps.svg)
*1: caminhe ao redor do objeto; 2: adicione fotos ou vídeo a um conjunto de dados; 3: reconstrua e confira o caminho das câmeras; 4: treine os splats; 5: compare foto, renderização e erro; 6: veja em 3D com Exibir > Ativar 3D. O Spirula Studio executa das etapas 2 a 6 em um único programa.*

## O que você precisa

Use um celular ou uma câmera que permita travar exposição e foco, um objeto imóvel e o Spirula Studio em um computador com placa de vídeo compatível.
O próprio Spirula Studio faz a extração de quadros, o alinhamento das câmeras, o mascaramento e o treinamento, então nenhuma outra ferramenta é necessária.
Comece com um único objeto com textura, como um vaso de planta ou um banco de praça, antes de tentar capturar um cômodo inteiro.

## Luz, lente e obturador

Fotografe sob luz suave e uniforme, como em um dia nublado ou com iluminação interna difusa.
Sol direto cria sombras que mudam de lugar e reflexos fortes que viram manchas nebulosas.
Trave manualmente o balanço de branco, o ISO e a exposição sempre que possível para manter a cor e o brilho estáveis.

![Três painéis de iluminação: o painel 1 (borda contínua, visto) mostra luz difusa uniforme sobre um vaso; o painel 2 (borda tracejada, cruz) mostra sol direto com reflexo e sombra hachurada; o painel 3 mostra a sombra do fotógrafo sobre o vaso.](graphics/02-lighting-even-vs-hard.svg)
*1: luz suave e uniforme de céu nublado ou ambiente difuso mantém as cores constantes; 2: sol direto ou uma lâmpada dura gera sombras marcadas e reflexos fortes; 3: luz atrás de você projeta sua própria sombra no objeto ao caminhar. Fotografe sob luz suave e uniforme e mantenha sua sombra fora do quadro.*

Use uma velocidade rápida do obturador para manter os quadros nítidos, porque o borrão de movimento transforma bordas em névoa.
Evite lentes grande-angulares abaixo de cerca de 35 mm equivalentes em câmeras comuns, pois a forte distorção nas bordas atrapalha o alinhamento das câmeras.
No celular, fique na lente principal sem usar zoom (evite a lente ultra-angular); dê um passo para trás, ou feche a abertura em uma câmera, para manter o objeto inteiro em foco.

![Dois painéis de comparação: à esquerda (borda contínua, visto), pulso curto do obturador (1) gera vaso nítido com pontos nos cantos (2); à direita (tracejada, cruz), janela longa em movimento (3) gera bordas borradas e arrastadas (4).](graphics/03-shutter-sharp-vs-blur.svg)
*1: exposição curta com obturador rápido; 2: bordas nítidas que mantêm os pontos de alinhamento limpos; 3: exposição longa com obturador lento em movimento; 4: bordas arrastadas que viram névoa. Use uma velocidade rápida do obturador para manter cada quadro nítido.*

## Movimento pela cena e cobertura

Caminhe ao redor do objeto em anéis com sobreposição na altura dos olhos, mais acima e mais abaixo.

![Duas vistas da caminhada ao redor de um objeto: à esquerda, vista de cima mostra um vaso no centro (1) dentro de um anel de oito câmeras voltadas para dentro (2); à direita, vista lateral mostra três anéis em altura alta (3), dos olhos (4) e baixa (5).](graphics/04-orbit-three-rings.svg)
*1: objeto imóvel no centro; 2: volta completa ao redor do objeto vista de cima com todas as fotos apontadas para dentro; 3: anel mais alto inclinado para baixo; 4: anel na altura dos olhos; 5: anel mais baixo inclinado para cima. Caminhe ao redor do objeto em anéis com sobreposição em três alturas.*

Dê passos laterais em vez de girar no mesmo lugar, criando paralaxe (objetos próximos se deslocam mais do que os distantes) para que o Spirula Studio possa medir a profundidade.
Faça cada superfície aparecer sobreposta entre fotos vizinhas, mantendo sua sombra, passantes e plantas balançando fora do enquadramento.
Caminhe ao redor de objetos sobre uma mesa em vez de girá-los diante de um ambiente fixo, pois um fundo fixo confunde o alinhamento das câmeras; se usar uma base giratória, mascare o fundo antes do treinamento.

![Três painéis de geometria: o 1 (contínuo, visto) mostra duas câmeras deslocadas de lado com raios cruzando no objeto próximo; o 2 (tracejado, cruz) mostra uma câmera girando no lugar; o 3 mostra dois quadros (3 e 4) com ampla sobreposição hachurada (5).](graphics/05-parallax-and-overlap.svg)
*1: dar passos laterais desloca o objeto sobre o fundo (paralaxe) para medir a profundidade; 2: girar no mesmo lugar não gera paralaxe; 3: enquadramento da primeira foto; 4: enquadramento da foto vizinha; 5: área sobreposta cobrindo a mesma superfície. Dê passos laterais em vez de girar no lugar e sobreponha cada superfície entre fotos vizinhas.*

## Objetos foscos contra objetos brilhantes

Superfícies foscas e com textura (pedra, tijolo, casca de árvore, tecido, madeira) se alinham com facilidade porque sua cor permanece constante de qualquer ângulo.
Plástico brilhante, metal polido, vidro, espelhos e paredes lisas mudam de aparência conforme você se move, gerando menos pontos para o alinhamento.
Cubra bem as estruturas foscas próximas em torno das partes brilhantes para travar as câmeras; objetos brilhantes também precisam de menos splats no treinamento.

![Três painéis de superfície: o 1 (visto) mostra um bloco fosco espalhando raios por igual para duas câmeras; o 2 (tracejado, cruz) mostra um bloco brilhante refletindo um feixe para uma câmera; o 3 (visto) mostra pontos na base fosca (3) ao redor de um frasco brilhante (4).](graphics/06-matte-vs-shiny.svg)
*1: superfícies foscas com textura mantêm a aparência de qualquer ângulo e alinham fácil; 2: superfícies brilhantes ou transparentes mudam conforme você se move e geram menos pontos; 3: estrutura fosca vizinha fotografada com cuidado para travar as câmeras; 4: objeto brilhante cercado por ela. Sempre cubra bem as estruturas foscas em torno das partes brilhantes.*

## Quantas imagens, e vídeo contra fotos

Fotografias trazem bordas mais nítidas do que vídeo, especialmente em rajadas nítidas com obturador rápido.
Não existe um número fixo ideal: o que importa é que cada superfície apareça em várias fotos vizinhas.
Você não precisa de centenas de fotos para começar, e para um único objeto mais de cerca de 1.500 fotos não traz ganho, porque fotos quase idênticas atrasam o alinhamento e enchem a memória de vídeo sem acrescentar novos ângulos; descarte as fotos excedentes das rajadas antes de importar.

Vídeo funciona quando o tempo é curto, desde que você se mova devagar com velocidade rápida do obturador.
O Spirula Studio consegue escolher automaticamente o quadro mais nítido em cada pequena janela do vídeo.

![Duas trilhas: a superior mostra cinco fotos nítidas espaçadas (1) ao lado de uma caixa tracejada com cruz e seis fotos empilhadas de rajada (2); a inferior mostra vídeo em três janelas de três quadros (3), descartando borrados e mantendo o mais nítido (4).](graphics/07-photos-vs-video-frames.svg)
*1: fotografias trazem bordas nítidas em pontos bem espaçados; 2: fotos quase idênticas de rajadas não somam novos ângulos e devem ser descartadas antes de importar; 3: vídeo dividido em pequenas janelas descartando quadros borrados; 4: o quadro mais nítido escolhido automaticamente em cada janela. Prefira fotos nítidas espaçadas ou mova-se devagar com obturador rápido no vídeo.*

## Levando as imagens para o Spirula Studio

![Janela inicial do Spirula Studio mostrando os sete botões de início à esquerda e as abas da lista Recentes à direita.](pictures/01-first-window.png)
*A primeira janela do Spirula Studio, com os sete botões de início, incluindo Abrir um exemplo... (Open an example...) e Criar um conjunto de dados a partir de fotos ou vídeo… (Create Dataset from Photos or Video...); o botão Como capturar uma cena para o Spirula Studio (How to capture a scene for Spirula Studio) abre este guia.*

1. Abra o Spirula Studio e clique em **Criar um conjunto de dados a partir de fotos ou vídeo…** (ou **Arquivo > Novo conjunto de dados…**).
2. Clique em **Adicionar fotos…** para uma pasta de fotos, ou **Adicionar um vídeo…** para clipes.
3. Para vídeo, corte as pontas tremidas na prévia com **Começar aqui** (`I`), **Terminar aqui** (`O`) e **Vídeo inteiro**, e defina a taxa ao lado de cada clipe (padrão `2` quadros por segundo, mostrado como `2 fps`; valores menores guardam menos quadros).
4. Para fotos, confira **Fotos para o conjunto de dados** (padrão **Copiar, recodificadas como JPEG**); escolha **Copiá-las** ou **Deixá-las onde estão** para pular a recodificação.
5. Escolha uma pasta de saída separada e vazia para o conjunto de dados com **Procurar…**.
6. Em **Configurações**, deixe **Qualidade** em **Alta (recomendada)**, **Câmera / lente** em **OpenCV**, **Compartilhamento de câmera** em **Uma câmera por pasta** e **Correspondência de imagens** em **Automático** para uma captura com lente única.
7. Marque **Ignorar quadros borrados** (padrão **Limiar de borrão** `8` pixels, mostrado como `8 px`) se as imagens parecerem pouco nítidas, e opcionalmente suba **Ignorar quadros parecidos** acima de `0` para descartar quadros quase iguais.
8. Para vídeo, você pode marcar **Adaptar a taxa ao movimento** para que curvas guardem mais quadros do que pausas; **Janela de nitidez** (padrão `3`; só aparece depois de abrir a seção **Avançado**) escolhe o quadro mais nítido de cada grupo.
9. Clique em **Criar o conjunto de dados** e aguarde a reconstrução terminar.
10. Confira **Quadros**, **Nitidez** (apenas em vídeo), **Pontos**, **Mapa de pareamento** e **Modelo** para ver um caminho de câmera suave, depois clique em **Abrir no treinador**.

![Tela de Novo conjunto de dados com uma pasta de fotos e um clipe de vídeo à esquerda, a prévia com alças de corte à direita e Quadros mantidos: cerca de 16 abaixo.](pictures/02-new-dataset-photos-and-video.png)
*A tela Novo conjunto de dados com uma pasta de fotos e um vídeo adicionados, a prévia com alças de corte, o campo de taxa 2 fps e a contagem Quadros mantidos: cerca de 16 (Frames kept: about 16).*

![Conjunto de dados concluído na aba Modelo mostrando 24 de 24 câmeras posicionadas em anel ao redor de 12.606 pontos esparsos, com a vista afastada para mostrar o anel inteiro e o botão Abrir no treinador no canto inferior esquerdo.](pictures/03-dataset-model-tab.png)
*Um conjunto de dados concluído na aba Modelo, depois de afastar a vista com a roda do mouse para mostrar o anel inteiro: as 24 câmeras posicionadas formam um anel limpo ao redor dos pontos esparsos, pronto para Abrir no treinador (Open in Trainer).*

## Treinando a cena

Confira a contagem de câmeras e pontos iniciais no topo da barra lateral do treinador (o resumo **Câmeras** e **pontos**).
Em **Predefinição**, **Uso geral (3dgs)** atende a maioria das cenas; para um único objeto centralizado, **Objeto centrado (centered-object)** reduz **Splats máximos** para `200000` e ativa o mascaramento de fundo quando existem máscaras.

Em **Opções básicas**, verifique a **Pasta de saída** (padrão: a pasta `outputs` do conjunto de dados) e, se quiser, digite um **Nome da execução** (se ficar vazio, a execução recebe o nome do conjunto de dados e o horário).
Deixe **Passos de treinamento** em `30000`, **Primitiva** em `3dgs`, **Correção de cor com grade bilateral** e **Correção de cor PPISP** marcadas (suavizando pequenas variações de exposição e cor), e **Correção de calibração** em `básica (basic)`.

![Tela do treinador antes do treinamento com a nuvem esparsa e o anel de câmeras à direita e os padrões de Opções básicas à esquerda, incluindo Splats máximos, Detalhe de cor (SH) e Supressão de resíduos flutuantes.](pictures/04-trainer-sidebar-before-training.png)
*A barra lateral do treinador com os padrões antes do treinamento: Splats máximos, Detalhe de cor (SH) e Supressão de resíduos flutuantes (Floater suppression) ficam em Opções básicas (Basic Options) ao lado da prévia esparsa.*

Três configurações equilibram detalhe e memória de vídeo:

- **Splats máximos** (padrão `1000000`): limita o total de splats.
  Para objetos brilhantes (vidro, cromo, pintura envernizada), informe um limite menor próximo da sua contagem inicial de pontos (por exemplo, `100000` a `250000`) para que menos splats, e maiores, mantenham os reflexos lisos em vez de pontilhados.
  Para cenas foscas ricas em detalhes (folhagem, tijolo, pedra), mantenha `1000000` ou mais se houver memória suficiente.
- **Detalhe de cor (SH)** (padrão `3`, faixa de `0` a `4`): define o grau de harmônicos esféricos, que controla como cor e brilho variam conforme o ângulo de visão.
  Mantenha `3` para reflexos, reduza em direção a `0` em cenas foscas para economizar memória de vídeo e tamanho de arquivo, e evite `4`, pois muitos visualizadores não oferecem suporte.
- **Memória de vídeo e resolução**: acompanhe **Risco de falta de memória: baixo**, **Risco de falta de memória: médio** ou **Risco de falta de memória: alto** na barra de memória, e passe o ponteiro sobre ela para ver **Maiores economias no pico**.
  Quando o risco estiver médio ou alto, reduza **Resolução da imagem** de **original** para `1/2`, limite **Lado máximo da imagem** (padrão `0`, sem limite), ou diminua **Splats máximos** e **Detalhe de cor (SH)**.

![Quatro quadros em duas colunas: à esquerda, poucas elipses grandes suaves com visto (1) acima de muitas elipses minúsculas pontilhadas com cruz (2); à direita, três câmeras vendo cores e formas distintas (3) acima de três vendo o mesmo círculo fosco (4).](graphics/08-splats-and-sh-balance.svg)
*1: menos splats, e maiores, mantêm reflexos brilhantes lisos; 2: splats minúsculos em excesso deixam superfícies brilhantes pontilhadas; 3: Detalhe de cor (SH) mais alto varia cor e brilho conforme o ângulo; 4: Detalhe de cor (SH) mais baixo mantém cor fosca constante e economiza memória de vídeo. Ajuste Splats máximos e Detalhe de cor (SH) conforme o objeto seja brilhante ou fosco.*

Clique em **Iniciar o treinamento**.
Quando o treinamento termina, o Spirula Studio salva `<run>.ply` (o modelo de splats pronto) e `<run>.tar` automaticamente em uma pasta com o nome da execução dentro de **Pasta de saída**, sem etapa de exportação.

![Tela do treinador após o treinamento padrão de 30.000 passos, mostrando o pato em splats 3D na vista e, abaixo, a barra de memória de vídeo em 0.41 / 1.12 / 12.00 GiB.](pictures/05-trainer-after-training-vram-bar.png)
*O treinador após o treinamento padrão de 30.000 passos, exibindo o splat treinado na Vista 3D e, abaixo, a barra de memória de vídeo (0.41 / 1.12 / 12.00 GiB). Durante o treinamento, o risco de falta de memória aparece ao lado da barra: a chance de o treinamento ficar sem memória de vídeo.*

## Lendo o resultado e corrigindo geometria fraca

Gire a **Vista 3D** durante o treinamento, usando **ao vivo** para atualizações e **câmeras** para as posições das câmeras (ambos marcados por padrão), e clique em **Redefinir a vista** para recentralizar.
Se a vista continuar vazia após o treinamento, mude **centro** para `mediana da nuvem de pontos` e clique novamente em **Redefinir a vista**.
Em **Métricas**, o gráfico abre por padrão em **PSNR** (clique com o botão direito para **SSIM**, **Perda** ou **Perda (log)**), e o resumo abaixo sempre imprime contagem de splats, PSNR, SSIM e perda.
Valores mais altos de PSNR e SSIM indicam maior fidelidade às suas fotos, embora pontuações altas nos ângulos das câmeras ainda possam esconder fiapos soltos ("resíduos flutuantes") visíveis fora do percurso.

Troque para **Imagens** para comparar **Foto** com **Renderização** usando **Imagens separadas** ou **Mistura**, com **Mapa de erro** marcado para que **Erro de detalhe** destaque as diferenças.

![Duas áreas: à esquerda, foto limpa (1), renderização com falha na borda e dois fiapos (2) e mapa de erro escuro marcando essas falhas em âmbar hachurado (3); à direita, vista de cima mostra o trajeto das câmeras (4) e vista lateral revelando resíduos flutuantes hachurados (5).](graphics/09-compare-and-floaters.svg)
*1: Foto; 2: Renderização mostrando falha de borda e fiapos soltos; 3: Erro de detalhe destacando cada diferença; 4: trajeto das câmeras onde as pontuações ainda podem parecer altas; 5: fiapos soltos (resíduos flutuantes) revelados ao girar fora do percurso. Verifique Imagens com Mapa de erro marcado e gire para fora do trajeto das câmeras para encontrar resíduos flutuantes.*

![Vista Imagens comparando três painéis lado a lado para um quadro de treinamento: Foto à esquerda, Renderização no centro e o mapa de calor Erro de detalhe à direita.](pictures/06-images-comparison.png)
*A vista Imagens comparando Foto, Renderização e Erro de detalhe (Detail error) lado a lado para uma foto de treinamento.*

Se superfícies parecerem ocas, tortas ou ruidosas:

- Suba **Supressão de resíduos flutuantes** (padrão `desativado (off)`) para `suave (mild)` ou `moderada (moderate)`; guarde `forte (strong)` para ruído teimoso, pois pode suavizar detalhes finos.
- Na tela do conjunto de dados, marque **Estimar profundidade e normais** para **Mapas de normais** (direção da superfície) e opcionalmente **Mapas de profundidade** (distância da superfície), com **MoGe-2 médio** em **Modelo de geometria**. Na primeira vez, clique em **Obter o modelo de geometria**: a central de aplicativos abre na página desse modelo, onde você vê o tamanho e depois a licença antes que qualquer coisa seja baixada. Instale o modelo ali e volte ao Spirula Studio. Em seguida, clique em **Atualizar o conjunto de dados** e treine novamente com **Usar os mapas de normais do conjunto de dados** (e opcionalmente **Usar os mapas de profundidade do conjunto de dados**) marcado.
- Abra **Editar a reconstrução** na tela do conjunto de dados se câmeras desgarradas saíram do trajeto.

## Vendo em 3D

Abra **Exibir** e verifique se **Ativar 3D** está marcado para ver a cena, ou qualquer `.ply` aberto por **Arquivo > Abrir um arquivo de splats…**, em 3D estereoscópico.
O Spirula Studio envia os dois olhos em lado a lado completo para a área de trabalho, então funciona em TVs e projetores 3D, headsets de VR, telas 3D sem óculos, qualquer monitor com óculos vermelho e ciano e um monitor 2D comum sem nenhuma mudança.

![Fluxo estéreo da esquerda para a direita: um quadro dividido em vista esquerda (1) e direita (2), com o vaso deslocado levemente em direções opostas, passando pelo filtro da área de trabalho (3) até um monitor 3D exibindo uma imagem com profundidade (4).](graphics/10-stereo-two-eyes-to-depth.svg)
*1: vista do olho esquerdo; 2: vista do olho direito ao lado em um quadro lado a lado completo; 3: a área de trabalho adaptando o par ao formato da tela 3D; 4: uma imagem com profundidade na tela. Mantenha Exibir > Ativar 3D marcado e ajuste formato, ordem dos olhos e limites de profundidade em Exibir > Configurações de tela.*

Com **Ativar 3D** marcado, **Largura de renderização por olho** (padrão `1024` pixels) aparece em **Exibir**; abra **Exibir > Configurações de tela** para escolher o formato da tela 3D, a ordem dos olhos e os limites de profundidade.

![A cena treinada no Spirula Studio com Exibir > Ativar 3D marcado, mostrada só com a vista do olho esquerdo. A imagem é um link para a imagem 3D, que contém as vistas dos dois olhos.](pictures/07-result-in-3d.pns)
*A cena treinada com Exibir > Ativar 3D marcado, mostrada aqui em uma só vista, a do olho esquerdo. Clique na imagem para abrir a imagem 3D com as duas vistas: um par lado a lado completo (PNG com o bloco sTER), em que a cena tem profundidade e os menus e painéis ficam planos no plano da tela.*

## Indo além

- **Gravações em 360 graus:** escolha **Câmara 360 (360-camera)** (no treinador, **Câmera 360 (360-camera)**) em **Predefinição** nas duas telas. Quem segura a câmera aparece em todas as imagens de 360 graus, então sempre mascare essa pessoa: na tela do conjunto de dados, essa predefinição já marca **Remover objetos em movimento ou indesejados** e preenche pessoas em **O que remover**; o item seguinte explica como obter os modelos necessários. Somente para um arquivo `.360` de uma GoPro, selecione também **Vistas em perspectiva** ou **Panorama equirretangular** em **Desdobrar em (vídeo 360)**.
- **Mascarando objetos em movimento ou bases giratórias:** marque **Remover objetos em movimento ou indesejados** (com **Esconder as áreas mascaradas também da reconstrução** marcado). São necessários dois modelos. Na primeira vez, clique em **Obter o modelo**: a central de aplicativos abre na página do modelo de mascaramento. Instale-o ali, volte e clique de novo em **Obter o modelo**: a segunda página é a do modelo que encontra as coisas pelo nome. Nas duas você vê o tamanho e depois a licença antes que qualquer coisa seja baixada. Depois escreva em **O que remover**, com palavras em inglês, o que deve ser mascarado e confira o resultado com **Testar a máscara…**. Corrija falhas em **Corrigir máscaras** (**Caneta** e **Propagar**) e escolha **Ignorar o que atrapalha** ou **Recortar o fundo** em **Modo de máscara**.
- **Pontos iniciais mais densos:** marque **Ativar reconstrução densa**. Na primeira vez, clique em **Obter o modelo de correspondência densa**: a central de aplicativos abre na página desse modelo, onde você vê o tamanho e depois a licença antes que qualquer coisa seja baixada. Instale o modelo ali e volte. Em seguida, clique em **Criar conjunto de dados** ou **Atualizar o conjunto de dados** e deixe **Nuvem densa** em **Pontos iniciais** no treinador.
- **Pausando e retomando:** use **Pausar** para inspecionar, ou **Parar** e depois **Parar e salvar** para retomar mais tarde em **Arquivo > Retomar treinamento…**.

## Créditos

- Método de captura e treinamento adaptado com nossas próprias palavras a partir do vídeo de Andrey Lebrov: [Train Gaussian Splats LIKE A BOSS](https://www.youtube.com/watch?v=QW8ec3qquHA).
- Etapas próprias do Spirula Studio conferidas com o tutorial em três partes de Olli Huttunen: [Parte 1](https://www.youtube.com/watch?v=VeHQKk8t67o), [Parte 2](https://www.youtube.com/watch?v=iUB1Fcrrpeg), [Parte 3](https://www.youtube.com/watch?v=YavvhW2p7cI).
- O Spirula Studio é de autoria de Harry Chen (`harry7557558`), distribuído sob a GNU General Public License v3.0 (GPL-3.0).

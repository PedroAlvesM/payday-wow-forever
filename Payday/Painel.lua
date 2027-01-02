-- Painel: a lista da bolsa com veredito e, no leilão, os itens para anunciar.
-- Todas as ações são funções sem mouse, chamadas pelo controle, por atalhos ou por macros.
local _, ns = ...
local P = {}
ns.Painel = P

local LARGURA, ALTURA = 960, 32 -- do painel; de cada linha
local larga = LARGURA -- em Oportunidades a janela alarga até o nome do item caber
local NOME = 520 -- espaço do nome do item na linha; em Oportunidades depende das colunas (ver Colunas)
-- A lista cresce de 8 até 20 linhas, conforme os itens e a tela. O card do item fica preso embaixo.
local LINHAS_MIN, LINHAS_MAX = 8, 20
local TOPO, CARTAO, BASE = 144, 240, 78 -- espaço das abas e do cabeçalho, do card (no mínimo) e dos botões
local FIXO = TOPO + 8 + CARTAO + BASE
local escala, cabem = 1, LINHAS_MIN -- cabem = linhas que a tela comporta
local visiveis = LINHAS_MIN
local HORAS = { "2 horas", "8 horas", "24 horas" }

local lista, indice, topo = {}, 1, 0
local oferta      -- anúncio em preparo do item escolhido: { chave, qtd, max, preco, estado }
local armado      -- cópia da oferta depois do 1º aperto; o 2º aperto anuncia exatamente isto
local postando    -- anúncio enviado, esperando a resposta do servidor
local pendente    -- o jogo pediu confirmação extra (aviso de manutenção)
local mensagem
local chegando    -- passou para esta aba pelo controle e ainda não parou nela
local mexeu       -- o jogador já escolheu uma linha; antes disso, a lista de anúncios fica no topo
local modo = "inicio" -- inicio | vender | achados | ofertas | guia | anuncios | giro | fazer (uma aba para cada)
function P.Modo() return modo end

---------------------------------------------------------------- janela
local f = CreateFrame("Frame", "PaydayPainel", UIParent, "BackdropTemplate")
P.quadro = f
f:SetSize(LARGURA, FIXO + LINHAS_MIN * ALTURA)
f:SetPoint("CENTER", 0, 0)
f:SetFrameStrata("DIALOG")
f:SetClampedToScreen(true)
f:EnableMouse(true)
f:SetMovable(true)
f:RegisterForDrag("LeftButton")
f:SetScript("OnDragStart", f.StartMoving)
-- Preso pelo topo: quando a lista cresce, as abas não saem do lugar.
local function Prender()
  local x, y = f:GetLeft(), f:GetTop()
  if not x or not y then return end
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
end
f:SetScript("OnDragStop", function() f:StopMovingOrSizing() Prender() end)
f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
f:SetBackdropColor(0.06, 0.05, 0.04, 1)
f:SetBackdropBorderColor(0.9, 0.75, 0.36, 0.8)
f:Hide()

local function Texto(pai, fonte, ponto, x, y, largura, alinhar, tamanho)
  local t = pai:CreateFontString(nil, "OVERLAY", fonte)
  t:SetPoint(ponto, x, y)
  t:SetWidth(largura)
  t:SetJustifyH(alinhar or "LEFT")
  -- As fontes prontas do jogo são pequenas para a tela de um portátil.
  local arquivo, _, efeito = t:GetFont()
  if arquivo then t:SetFont(arquivo, tamanho or 14, efeito) end
  return t
end

local titulo = Texto(f, "GameFontNormalLarge", "TOPLEFT", 14, -12, 320, "LEFT", 16)
local idade = Texto(f, "GameFontHighlightSmall", "TOPRIGHT", -40, -14, 320, "RIGHT", 13)

local fechar = CreateFrame("Button", nil, f, "UIPanelCloseButton")
fechar:SetPoint("TOPRIGHT", 0, 0)
fechar:SetScript("OnClick", function() P.Fechar() end)

-- Mouse em cima da linha: a janelinha do jogo, com o nome completo e os detalhes do item.
-- No controle, a descrição vai dentro do card (ver Descricao): ao lado, cobriria a lista numa tela pequena.
local function Mostrar(l)
  local g = l.item
  local link = g and (g.link and g.link:find("item:") and g.link or g.info.link)
  if not link or ns.ModoControle() then
    if GameTooltip:IsOwned(l) then GameTooltip:Hide() end
    return
  end
  GameTooltip:SetOwner(l, "ANCHOR_RIGHT")
  local naBolsa = g.bolsa and C_Container.GetContainerItemInfo(g.bolsa, g.espaco)
  -- Pela bolsa, a janelinha também sabe se o item já está vinculado a você.
  if naBolsa and naBolsa.itemID == g.itemID then GameTooltip:SetBagItem(g.bolsa, g.espaco) else GameTooltip:SetHyperlink(link) end
  GameTooltip:Show()
end

local linhas = {}
P.linhas = linhas
for i = 1, LINHAS_MAX do
  local l = CreateFrame("Button", nil, f)
  l:SetSize(LARGURA - 24, ALTURA)
  l:SetPoint("TOPLEFT", 12, -TOPO - (i - 1) * ALTURA)
  l.fundo = l:CreateTexture(nil, "BACKGROUND")
  l.fundo:SetAllPoints()
  l.fundo:SetColorTexture(0.9, 0.75, 0.36, 0.22)
  l.icone = l:CreateTexture(nil, "ARTWORK")
  l.icone:SetSize(26, 26)
  l.icone:SetPoint("LEFT", 4, 0)
  l.npc = Texto(l, "GameFontHighlight", "LEFT", 3, -8, 28, "CENTER", 11)
  l.npc:SetTextColor(1, 0.70, 0.30)
  l.npc:SetShadowOffset(1, -1)
  l.nome = Texto(l, "GameFontHighlight", "LEFT", 38, 0, NOME, "LEFT", 15)
  l.nome:SetWordWrap(false)
  l.preco = Texto(l, "GameFontHighlight", "LEFT", 564, 0, 146, "RIGHT", 15)
  l.rotulo = Texto(l, "GameFontNormalSmall", "RIGHT", -6, 0, 156, "RIGHT", 13)
  -- Oportunidades de compra: seis valores no lugar do preço único (ver COLUNAS).
  l.valores = {}
  for n = 1, 6 do l.valores[n] = Texto(l, "GameFontHighlight", "LEFT", 0, 0, 86, "RIGHT", 13) l.valores[n]:SetWordWrap(false) end
  l:SetScript("OnClick", function() P.Escolher(topo + i) end)
  l:SetScript("OnEnter", Mostrar)
  l:SetScript("OnLeave", function() if GameTooltip:IsOwned(l) then GameTooltip:Hide() end end)
  linhas[i] = l
end

-- Cabeçalho da lista: o nome de cada coluna muda com a aba.
local cabecalho = {
  Texto(f, "GameFontNormal", "TOPLEFT", 50, 4 - TOPO + 14, NOME, "LEFT", 12),
  Texto(f, "GameFontNormal", "TOPLEFT", 576, 4 - TOPO + 14, 146, "RIGHT", 12),
  Texto(f, "GameFontNormal", "TOPRIGHT", -18, 4 - TOPO + 14, 156, "RIGHT", 12),
}
for n = 1, 6 do cabecalho[3 + n] = Texto(f, "GameFontNormal", "TOPLEFT", 0, 4 - TOPO + 14, 86, "RIGHT", 12) end
P.cabecalho = cabecalho
local COLUNAS = {
  vender = { "Item e quantidade", "Leilão, cada", "Sugestão" },
  ofertas = { "Quantidade e item", "", "Lucro estimado", "Preço, cada", "Você paga", "Média, cada", "Vender, cada", "Você recebe", "Saída estimada" },
  guia = { "Item que vende bem", "", "Situação", "Menor preço", "Compre até", "Vende por", "Vendas por dia", "Anúncios que vendem" },
  leilao = { "Item e quantidade", "", "Sugestão", "Menor preço", "Mediana", "Maior preço", "Valor sugerido" }, -- Vender, no leilão
  anuncios = { "Item e quantidade", "Seu preço, cada", "Situação" },
  fazer = { "Item que você cria", "Lucro por vez", "Compensa?" },
  achados = { "Equipamento", "Preço", "Melhora" },
  giro = { "Item", "Menor preço, cada", "Saída estimada" },
  vendas = { "Item", "Você recebeu, total", "Quantidade" },
}

local function Arredondar(preco)
  if C_AuctionHouse.SupportsCopperValues() then return math.max(1, math.floor(preco)) end
  return math.max(100, math.ceil(preco / 100) * 100)
end

-- Vender, no leilão, e Oportunidades de compra: cada coluna tem a largura do maior valor da lista, para ouro, prata e
-- cobre caberem numa linha só; o nome do item fica com o que sobra. Enquanto a aba está aberta as
-- colunas só crescem, para não dançarem quando a quantidade muda.
local ROTULO, VAO = 156, 8
local alargou -- as larguras das linhas não são mais as normais
local medidas, regua = nil, { Texto(f, "GameFontHighlight", "TOPLEFT", 0, 0, 0, "LEFT", 13), Texto(f, "GameFontNormal", "TOPLEFT", 0, 0, 0, "LEFT", 12), Texto(f, "GameFontHighlight", "TOPLEFT", 0, 0, 0, "LEFT", 15) }
for _, t in ipairs(regua) do t:Hide() end
local function Medir(t, texto)
  t:SetText(texto)
  local n = math.ceil(t:GetUnboundedStringWidth()) + 6
  t:SetText("")
  return n
end
local function NomeDaOferta(o) return ns.Ofertas.Quantos(o) .. (o.link or o.info.nome) end
-- As abas com vários valores por linha; nas outras, nil.
local function VariosValores() return (modo == "ofertas" or modo == "guia") and modo or modo == "vender" and ns.Mercado.aberto and "leilao" or nil end
local function ValoresDaLinha(g)
  if modo == "ofertas" then return ns.Ofertas.Valores(g) end
  if modo == "guia" then return ns.Guia.Valores(g) end
  local v, salvo = ns.Mercado.Vivo(g), g.veredito.leilao
  salvo = salvo and ns.Dinheiro(salvo) or "sem preço"
  if g.banco and not (v and v.menor) then return { salvo, "-", "-", "-" } end
  if not v then return { salvo, "...", "...", "..." } end
  local nada = v.falhou and "?" or "-"
  if not v.menor then return { salvo, nada, nada, nada } end
  local mais = v.mais and "+" or ""
  return { ns.Dinheiro(v.menor), ns.Dinheiro(v.mediana) .. mais, ns.Dinheiro(v.maior) .. mais, ns.Dinheiro(Arredondar(v.sugerido)) }
end
local function NomeDaLinha(g)
  if modo == "ofertas" then return NomeDaOferta(g) end
  return (g.link or g.info.nome) .. (g.total > 1 and " x" .. g.total or "") .. (g.banco and " |cff99bff2(no banco)|r" or "")
end
local cartao
local function Alargar(l)
  if l == larga then return end
  larga = l
  f:SetWidth(l)
  for _, x in ipairs(linhas) do x:SetWidth(l - 24) end
  cartao:SetWidth(l - 24)
end
local function Colunas()
  local qual = VariosValores()
  if medidas and medidas.de ~= qual then medidas = nil end
  if not qual then
    if not alargou then return end
    alargou = nil
    Alargar(LARGURA)
    for _, l in ipairs(linhas) do l.nome:SetWidth(NOME) l.rotulo:SetWidth(ROTULO) end
    cabecalho[1]:SetWidth(NOME)
    cabecalho[3]:SetWidth(ROTULO)
    return
  end
  local nova = not medidas
  if nova then
    alargou = true
    medidas = { de = qual }
    for n = 1, 6 do medidas[n] = COLUNAS[qual][3 + n] and Medir(regua[2], COLUNAS[qual][3 + n]) or 0 end
    medidas[7] = Medir(regua[2], COLUNAS[qual][3])
    medidas[8] = 0
  end
  local antes = table.concat(medidas, " ")
  for _, o in ipairs(lista) do
    for n, texto in ipairs(ValoresDaLinha(o)) do medidas[n] = math.max(medidas[n], Medir(regua[1], texto)) end
    medidas[7] = math.max(medidas[7], Medir(regua[1], qual == "ofertas" and ns.Ofertas.Rotulo(o) or qual == "guia" and ns.Guia.ROTULO[o.codigo][1] or ns.Veredito.ROTULO[o.veredito.codigo][1]))
    medidas[8] = math.max(medidas[8], Medir(regua[3], NomeDaLinha(o)))
  end
  if not nova and antes == table.concat(medidas, " ") then return end
  local colunas = #COLUNAS[qual] - 3
  local precisa = 24 + 6 + 38 + (colunas + 1) * VAO
  for n = 1, 8 do precisa = precisa + medidas[n] end
  Alargar(math.max(LARGURA, math.min(precisa, math.floor((UIParent:GetWidth() - 12) / escala))))
  local x = larga - 24 - 6 - medidas[7]
  for n = colunas, 1, -1 do
    x = x - VAO - medidas[n]
    for _, l in ipairs(linhas) do
      l.valores[n]:SetWidth(medidas[n])
      l.valores[n]:SetPoint("LEFT", x, 0)
    end
    cabecalho[3 + n]:SetWidth(medidas[n])
    cabecalho[3 + n]:SetPoint("TOPLEFT", 12 + x, 4 - TOPO + 14)
  end
  for _, l in ipairs(linhas) do l.nome:SetWidth(x - VAO - 38) l.rotulo:SetWidth(medidas[7]) end
  cabecalho[1]:SetWidth(x - VAO - 38)
  cabecalho[3]:SetWidth(medidas[7])
end

-- Tela inicial: quanto gastou, quanto ganhou e o lucro no leilão, em números grandes.
local inicio = CreateFrame("Frame", nil, f)
P.inicio = inicio
inicio:SetPoint("TOPLEFT", 12, -TOPO)
inicio:SetPoint("BOTTOMRIGHT", -12, BASE)
inicio:Hide()
inicio.quadros = {}
for i = 1, 3 do
  local q = CreateFrame("Frame", nil, inicio)
  q:SetSize(284, 132)
  q:SetPoint("TOPLEFT", (i - 1) * 296, -20)
  q.fundo = q:CreateTexture(nil, "BACKGROUND")
  q.fundo:SetAllPoints()
  q.fundo:SetColorTexture(1, 1, 1, 0.06)
  q.rotulo = Texto(q, "GameFontHighlight", "TOPLEFT", 14, -14, 256, "LEFT", 16)
  q.rotulo:SetTextColor(0.72, 0.68, 0.60)
  q.valor = Texto(q, "GameFontHighlight", "TOPLEFT", 14, -46, 262, "LEFT", 30)
  q.valor:SetWordWrap(false)
  q.detalhe = Texto(q, "GameFontHighlight", "BOTTOMLEFT", 14, 12, 256, "LEFT", 13)
  q.detalhe:SetTextColor(0.72, 0.68, 0.60)
  inicio.quadros[i] = q
end
inicio.nota = Texto(inicio, "GameFontHighlight", "TOPLEFT", 4, -176, LARGURA - 40, "LEFT", 15)
inicio.nota:SetTextColor(0.80, 0.76, 0.68)
inicio.nota:SetSpacing(5)
local function DesenharInicio()
  inicio:SetShown(modo == "inicio")
  if modo ~= "inicio" then return end
  local gasto, compras, desde = ns.Compras.Gasto()
  local ganho, vendas = ns.Vendas.Ganho()
  local lucro = ganho - gasto
  local cor = lucro < 0 and { 1, 0.45, 0.45 } or { 0.45, 0.90, 0.45 }
  for i, d in ipairs({
    { "Você gastou", ns.Dinheiro(gasto), compras == 1 and "1 compra" or compras .. " compras" },
    { "Você ganhou", ns.Dinheiro(ganho), (vendas == 1 and "1 venda" or vendas .. " vendas") .. ", já sem a taxa" },
    { lucro < 0 and "Prejuízo até agora" or "Lucro até agora", ns.Dinheiro(math.abs(lucro)), "ganhou menos gastou", cor },
  }) do
    local q = inicio.quadros[i]
    q.rotulo:SetText(d[1])
    q.valor:SetText(d[2])
    q.valor:SetTextColor(unpack(d[4] or { 1, 1, 1 }))
    q.detalhe:SetText(d[3])
  end
  inicio.nota:SetText(("O que você comprou e ainda não vendeu conta como gasto.\nAs vendas entram quando você abre o correio, antes de recolher o dinheiro.\nDepósitos perdidos não entram na conta.\nConto todas as compras desde %s. Antes disso, só a última de cada item."):format(date("%d/%m", desde)))
end

local vazio = Texto(f, "GameFontHighlight", "TOP", 0, -224, 760, "CENTER", 16)
-- Card do item escolhido: ícone, nome e selo em cima; a conclusão; os números em quadros; uma nota embaixo.
cartao = CreateFrame("Frame", nil, f, "BackdropTemplate")
cartao:SetSize(LARGURA - 24, CARTAO)
cartao:SetPoint("BOTTOMLEFT", 12, BASE)
cartao:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
cartao:SetBackdropColor(0.12, 0.10, 0.08, 1)
cartao:SetBackdropBorderColor(1, 1, 1, 0.12)
cartao.faixa = cartao:CreateTexture(nil, "ARTWORK")
cartao.faixa:SetPoint("TOPLEFT")
cartao.faixa:SetPoint("BOTTOMLEFT")
cartao.faixa:SetWidth(4)
cartao.icone = cartao:CreateTexture(nil, "ARTWORK")
cartao.icone:SetSize(36, 36)
cartao.icone:SetPoint("TOPLEFT", 12, -6)
cartao.nome = Texto(cartao, "GameFontHighlight", "TOPLEFT", 54, -15, 600, "LEFT", 17)
cartao.nome:SetWordWrap(false)
cartao.descricao = Texto(cartao, "GameFontHighlight", "TOPLEFT", 14, -48, LARGURA - 52, "LEFT", 13)
cartao.descricao:SetTextColor(0.72, 0.82, 0.95)
cartao.frase = Texto(cartao, "GameFontHighlight", "TOPLEFT", 14, -48, LARGURA - 52, "LEFT", 15)
cartao.frase:SetSpacing(3)
cartao.selo = Texto(cartao, "GameFontHighlight", "TOPRIGHT", -12, -16, 196, "RIGHT", 15)
cartao.quadros = {}
for i = 1, 8 do
  local c = CreateFrame("Frame", nil, cartao)
  c:SetSize(208, 40)
  c:SetPoint("TOPLEFT", cartao.frase, "BOTTOMLEFT", ((i - 1) % 4) * 213, -8 - math.floor((i - 1) / 4) * 44)
  c.fundo = c:CreateTexture(nil, "BACKGROUND")
  c.fundo:SetAllPoints()
  c.fundo:SetColorTexture(1, 1, 1, 0.05)
  c.rotulo = Texto(c, "GameFontHighlight", "TOPLEFT", 7, -5, 198, "LEFT", 11)
  c.rotulo:SetTextColor(0.72, 0.68, 0.60)
  c.valor = Texto(c, "GameFontHighlight", "TOPLEFT", 7, -19, 198, "LEFT", 16)
  c.valor:SetWordWrap(false)
  cartao.quadros[i] = c
end
cartao.nota = Texto(cartao, "GameFontHighlight", "BOTTOMLEFT", 14, 8, LARGURA - 52, "LEFT", 12)
cartao.nota:SetTextColor(0.72, 0.68, 0.60)
local frente = CreateFrame("Frame", nil, f) -- o aviso aparece por cima do card, na parte de baixo dele
frente:SetAllPoints()
frente:SetFrameLevel((cartao:GetFrameLevel() or 1) + 5)
local aviso = Texto(frente, "GameFontNormal", "BOTTOMLEFT", 26, BASE + 8, LARGURA - 52)

-- Barra de rolagem: mostra a posição na lista. No mouse, dá para arrastar ou usar a roda.
local barra = CreateFrame("Slider", nil, f)
P.barra = barra
barra:SetOrientation("VERTICAL")
barra:SetPoint("TOPRIGHT", -2, -TOPO)
barra:SetWidth(8)
barra:SetValueStep(1)
barra:SetObeyStepOnDrag(true)
barra.fundo = barra:CreateTexture(nil, "BACKGROUND")
barra.fundo:SetAllPoints()
barra.fundo:SetColorTexture(1, 1, 1, 0.08)
barra:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
barra.dedo = barra:GetThumbTexture()
barra.dedo:SetVertexColor(0.9, 0.75, 0.36, 0.9)
barra.dedo:SetSize(8, 24)
barra:Hide()
barra:SetScript("OnValueChanged", function(_, valor, doJogador)
  valor = math.floor(valor + 0.5)
  if doJogador and valor ~= indice then P.Escolher(valor) end
end)
f:EnableMouseWheel(true)
f:SetScript("OnMouseWheel", function(_, giro)
  local alvo = math.max(1, math.min(#lista, indice - giro))
  if #lista > 0 and alvo ~= indice then P.Escolher(alvo) end
end)
local ajuda1 = Texto(f, "GameFontHighlight", "BOTTOMLEFT", 16, 50, LARGURA - 32, "LEFT", 18)
local ajuda2 = Texto(f, "GameFontHighlight", "BOTTOMLEFT", 16, 16, LARGURA - 32, "LEFT", 18)

-- Abas. Longe do leilão, Oportunidades e Para seu personagem ficam apagadas.
-- Cada uma com um ícone do próprio jogo.
local ICONES = "Interface\\Icons\\"
-- A largura acompanha o nome, mais uma folga igual para todas; o \n quebra os nomes longos em duas linhas.
local ABAS = {
  { "inicio", "Início", "INV_Misc_Book_09", 52 }, { "vender", "Vender", "INV_Misc_Coin_02", 78 }, { "ofertas", "Oportunidades\nde compra", "INV_Misc_Bag_10_Blue", 122 },
  { "guia", "Vale ficar\nde olho", "INV_Misc_Eye_01", 76 },
  { "anuncios", "Anunciados", "INV_Misc_Note_01", 100 }, { "fazer", "Profissões", "Trade_BlackSmithing", 92 },
  { "achados", "Para seu\npersonagem", "INV_Misc_Spyglass_03", 106 }, { "giro", "Estatísticas", "INV_Misc_Coin_17", 98 },
}
-- Uma frase embaixo das abas diz o que a aba mostra.
local EXPLICA = {
  inicio = "O resultado das suas compras e vendas no leilão.",
  vender = "O que dá para vender da sua bolsa, com o preço sugerido. O que compensa vem primeiro.",
  bolsa = "O que dá para vender da sua bolsa e o que fazer com cada item.",
  ofertas = "Itens baratos agora, para revender com lucro ou usar na sua profissão.",
  guia = "Itens que vendem bem na região e cabem no seu ouro. Compre quando o preço cair.",
  anuncios = "O que você está vendendo agora e se o preço ainda está bom.",
  fazer = "Itens que você pode criar com as suas profissões e quanto cada um rende.",
  achados = "Equipamentos melhores que os seus, por um preço que cabe no seu bolso.",
  giro = "O que mais sai deste leilão, pelo que sumiu entre os seus scans.",
  vendas = "O que você já vendeu no leilão.",
}
local function Disponivel(alvo) return ns.Mercado.aberto or (alvo ~= "ofertas" and alvo ~= "achados") end
local abas, abaX = {}, 47
for i, a in ipairs(ABAS) do
  local b = CreateFrame("Button", nil, f)
  local larga = a[4] + 16
  b:SetSize(larga, 58)
  b:SetPoint("TOPLEFT", abaX, -40)
  abaX = abaX + larga + 2
  b.fundo = b:CreateTexture(nil, "BACKGROUND")
  b.fundo:SetAllPoints()
  b.risca = b:CreateTexture(nil, "ARTWORK")
  b.risca:SetPoint("BOTTOMLEFT")
  b.risca:SetPoint("BOTTOMRIGHT")
  b.risca:SetHeight(3)
  b.risca:SetColorTexture(0.9, 0.75, 0.36, 1)
  b.icone = b:CreateTexture(nil, "ARTWORK")
  b.icone:SetSize(22, 22)
  b.icone:SetPoint("TOP", 0, -3)
  b.icone:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- corta a moldura do ícone
  b.texto = Texto(b, "GameFontHighlight", "CENTER", 0, -13, larga, "CENTER", 14)
  b:SetScript("OnClick", function() P.IrPara(a[1]) end)
  abas[i] = b
end
local explica = Texto(f, "GameFontHighlight", "TOPLEFT", 16, -103, LARGURA - 32, "LEFT", 13)
explica:SetTextColor(0.72, 0.68, 0.60)
explica:SetWordWrap(false)
-- Oportunidades de compra: campo de marcar, que começa desmarcado.
local filtro = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
P.filtro = filtro
filtro:SetSize(24, 24)
filtro:SetPoint("TOPRIGHT", -284, -98)
filtro:SetHitRectInsets(0, -270, 0, 0) -- clicar no texto também marca
filtro:SetScript("OnClick", function() P.Duracao() end)
filtro.texto = Texto(f, "GameFontHighlight", "TOPRIGHT", -12, -103, 268, "LEFT", 13)
local abaAntes = Texto(f, "GameFontHighlight", "TOPLEFT", 10, -58, 34, "CENTER", 18)
local abaDepois = Texto(f, "GameFontHighlight", "TOPLEFT", LARGURA - 44, -58, 34, "CENTER", 18)

-- Botões para quem está no mouse; no controle aparecem as dicas no lugar.
-- Cada aba mostra só o que vale nela: { ação, valor, { modo = nome }, vale longe do leilão }
local botoes = {}
for i, b in ipairs({
  { "Confirmar", nil, { vender = "Anunciar", anuncios = "Retirar", ofertas = "Comprar", achados = "Favorito" } },
  { "Escanear", nil, { inicio = "Escanear", vender = "Escanear", anuncios = "Conferir", giro = "Escanear", fazer = "Escanear", guia = "Escanear", ofertas = "Escanear", achados = "Procurar" } },
  { "Preco", -1, { vender = "Preço -" } }, { "Preco", 1, { vender = "Preço +" } },
  { "Quantidade", -1, { vender = "Qtd -", ofertas = "Qtd -" } }, { "Quantidade", 1, { vender = "Qtd +", ofertas = "Qtd +" } },
  { "Quantidade", 1, { giro = "Mudar ordem" }, true },
  { "Duracao", nil, { vender = "Duração", giro = "Suas vendas" }, true },
}) do
  local botao = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  botao:SetSize(92, 32)
  botao:SetScript("OnClick", function() P[b[1]](b[2]) end)
  botao.nomes, botao.longe = b[3], b[4]
  botoes[i] = botao
end

---------------------------------------------------------------- desenho
local Completar
local function Escolhido() return lista[indice] end

-- O que você pagou e o que sobra vendendo a este preço.
local function PorCompra(c, id, preco)
  local nome, pago = ns.Compras.Pago(id)
  if not pago then return end
  local t, r = c.quadros, ns.Compras.Resultado(id, preco)
  t[#t + 1] = { nome .. ", cada", ns.Dinheiro(pago) }
  if r then t[#t + 1] = { r < 0 and "Prejuízo, cada" or "Lucro, cada", ns.Dinheiro(math.abs(r)), r < 0 and { 1, 0.4, 0.4 } or { 0.45, 0.90, 0.45 } } end
end

-- O que o card mostra: { nome, selo, cor, frase, quadros = { { rótulo, valor, cor } }, nota }
local function DadosDoCartao(g)
  if modo == "anuncios" then return ns.Anuncios.Cartao(g) end
  if modo == "fazer" then return ns.Fabrica.Cartao(g) end
  if modo == "ofertas" then return ns.Ofertas.Cartao(g) end
  if modo == "guia" then return ns.Guia.Cartao(g) end
  if modo ~= "vender" then
    local tela = modo == "achados" and ns.Achados or ns.Vendas
    local nome, resto = tela.Detalhe(g):match("^([^\n]*)\n?(.*)$")
    return { nome = nome, frase = resto }
  end
  local r = g.veredito
  local rotulo = ns.Veredito.ROTULO[r.codigo]
  local c = { nome = g.link or g.info.nome, selo = rotulo[1], cor = { rotulo[2], rotulo[3], rotulo[4] }, frase = r.motivo .. (r.melhora and " " .. ns.Equipamento.Para() or "") }
  local vezes = ns.Anuncios.Vezes(g.itemID, g.link)
  if vezes > 0 then c.frase = c.frase .. "\nJá foi anunciado " .. vezes .. (vezes == 1 and " vez." or " vezes.") end
  local vendedor = r.vendedor > 0 and ns.Dinheiro(r.vendedor) or "não compra"
  if g.banco or not ns.Mercado.aberto then
    c.quadros = { { "Leilão, cada", r.leilao and ns.Dinheiro(r.leilao) or "sem preço" }, { "Vendedor paga", vendedor }, { g.banco and "No banco" or "Na bolsa", ns.Milhar(g.total) } }
    local noBanco = not g.banco and ns.Banco.Quantos(g.itemID) or 0
    if noBanco > 0 then c.quadros[4] = { "No banco", ns.Milhar(noBanco) } end
    c.nota = r.leilao and "Preço do scan de " .. ns.Idade(r.quando) .. "." or ""
    local visto = g.banco or noBanco > 0 and select(2, ns.Banco.Quantos(g.itemID))
    if visto then c.nota = c.nota .. (c.nota ~= "" and " " or "") .. "Banco visto " .. ns.Idade(visto) .. "." end
    PorCompra(c, g.itemID, r.leilao)
    return c
  end
  local o = oferta
  if not o or o.chave ~= g.chave then return c end
  c.nota = o.estado == "conferindo" and "Conferindo os anúncios agora..."
    or o.estado == "scan" and (r.leilao and (o.vazio and "Ninguém está anunciando agora: este é o preço salvo." or "O leilão não respondeu: este é o preço salvo.") or "Não achei anúncios deste item: sugeri um pouco acima do que o vendedor paga.")
    or o.ajustado and "Preço ajustado por você."
    or o.parede and ("Logo abaixo de uma quantidade grande: %s a %s. Na sua frente, só %s mais baratas, que devem sair antes."):format(ns.Milhar(o.parede), ns.Dinheiro(o.meu and o.preco or o.preco + 1), ns.Milhar(o.ignorado))
    or ("1 cobre abaixo do menor anúncio" .. (o.ignorado and o.ignorado > 0 and ", ignorando um perdido muito barato." or "."))
  if o.estado == "aovivo" and o.meu and not o.parede and not o.ajustado then c.nota = "Igual ao seu próprio anúncio." end
  local ruim = o.preco * (1 - ns.Mercado.TAXA) <= r.vendedor
  c.quadros = {
    { "Preço, cada", ns.Dinheiro(o.preco), ruim and { 1, 0.4, 0.4 } }, { "Quantidade", ("%d de %d"):format(o.qtd, g.total) },
    { "Duração", HORAS[ns.db.opcoes.duracao] }, { "Vendedor paga, cada", vendedor },
    { "Se vender, você recebe", ns.Dinheiro(o.preco * o.qtd * (1 - ns.Mercado.TAXA)), { 0.45, 0.90, 0.45 } }, { "Depósito agora", o.deposito and ns.Dinheiro(o.deposito) or "?" },
  }
  if ruim then c.nota = "|cffff6060Neste preço o vendedor paga igual ou mais.|r" end
  if g.info.qualidade == 0 then c.nota = c.nota .. "\n|cffffb060" .. ns.AVISO_CINZA .. "|r" end
  local noBanco, visto = ns.Banco.Quantos(g.itemID)
  if noBanco > 0 then c.nota = c.nota .. (" No banco há mais %s (visto %s)."):format(ns.Milhar(noBanco), ns.Idade(visto)) end
  PorCompra(c, g.itemID, o.preco)
  return c
end

-- A descrição do jogo para o item escolhido, numa linha corrida: o controle não tem a janelinha do mouse.
local DESCRICAO = 230 -- letras: umas duas linhas do card
local function Descricao(g)
  local api = rawget(_G, "C_TooltipInfo")
  local link = g.link and g.link:find("item:") and g.link or g.info.link
  if not api or not link or not ns.ModoControle() then return "" end
  local naBolsa = g.bolsa and C_Container.GetContainerItemInfo(g.bolsa, g.espaco)
  local dados
  if naBolsa and naBolsa.itemID == g.itemID then dados = api.GetBagItem(g.bolsa, g.espaco) else dados = api.GetHyperlink(link) end
  local tipos, t = Enum.TooltipDataLineType or {}, {}
  for i, l in ipairs(dados and dados.lines or {}) do
    local texto, direita = l.leftText, l.rightText
    local secreto = issecretvalue and (issecretvalue(texto) or issecretvalue(direita))
    -- A 1ª linha é o nome, e o preço do vendedor já está nos quadros.
    if i > 1 and not secreto and texto and texto:find("%S") and not (l.type and l.type == tipos.SellPrice) then
      t[#t + 1] = (texto .. (direita and direita ~= "" and " " .. direita or "")):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""):gsub("%s+", " ")
    end
  end
  local tudo = table.concat(t, " · ")
  if #tudo <= DESCRICAO then return tudo end
  return (tudo:sub(1, DESCRICAO):gsub("%s%S*$", "")) .. "..."
end

local function DesenharCartao(g)
  cartao:SetShown(g ~= nil)
  local c = g and DadosDoCartao(g) or { nome = "", frase = "" }
  local cor = c.cor or { 0.90, 0.75, 0.36 }
  cartao.faixa:SetColorTexture(cor[1], cor[2], cor[3], 1)
  if g then cartao.icone:SetTexture(g.info.icone) end
  cartao.nome:SetText(c.nome)
  cartao.selo:SetText(c.selo or "")
  cartao.selo:SetTextColor(cor[1], cor[2], cor[3])
  local descricao = g and Descricao(g) or ""
  cartao.descricao:SetText(descricao)
  cartao.frase:SetPoint("TOPLEFT", 14, -48 - (descricao ~= "" and cartao.descricao:GetStringHeight() + 6 or 0))
  cartao.frase:SetText(c.frase)
  for i, quadro in ipairs(cartao.quadros) do
    quadro:SetPoint("TOPLEFT", cartao.frase, "BOTTOMLEFT", ((i - 1) % 4) * 213, -8 - math.floor((i - 1) / 4) * 44)
    local d = c.quadros and c.quadros[i]
    quadro:SetShown(d ~= nil)
    quadro.rotulo:SetText(d and d[1] or "")
    quadro.valor:SetText(d and d[2] or "")
    if d and d[3] then quadro.valor:SetTextColor(unpack(d[3])) else quadro.valor:SetTextColor(1, 1, 1) end
  end
  cartao.nota:SetText(c.nota or "")
end

-- Ajusta a altura ao número de itens e deixa o card embaixo, crescendo para cima se o texto for longo.
local function Arrumar(g)
  -- Profissões tem muitas receitas e ficaria enorme: fica no tamanho menor, com rolagem.
  local maximo = modo == "fazer" and LINHAS_MIN or cabem
  local altura = FIXO + math.max(LINHAS_MIN, math.min(#lista, maximo)) * ALTURA
  f:SetHeight(altura)
  local recado = aviso:GetText() or ""
  local fundo = recado ~= "" and (aviso:GetStringHeight() or 0) + 6 or 0
  cartao.nota:ClearAllPoints()
  cartao.nota:SetPoint("BOTTOMLEFT", 14, 8 + fundo)
  local card = 0
  if g then
    local quadros = 0
    for i, quadro in ipairs(cartao.quadros) do if quadro:IsShown() then quadros = math.ceil(i / 4) end end
    local nota = (cartao.nota:GetText() or "") ~= "" and (cartao.nota:GetStringHeight() or 0) + 6 or 0
    local descricao = (cartao.descricao:GetText() or "") ~= "" and cartao.descricao:GetStringHeight() + 6 or 0
    card = math.max(CARTAO, 48 + descricao + (cartao.frase:GetStringHeight() or 0) + 8 + quadros * 44 + nota + fundo + 8)
    cartao:SetHeight(card)
  end
  visiveis = math.max(3, math.min(LINHAS_MAX, math.floor((altura - TOPO - 8 - BASE - math.max(card, CARTAO)) / ALTURA)))
  local rola = #lista > visiveis
  barra:SetShown(rola)
  if rola then
    local alto = visiveis * ALTURA
    barra:SetHeight(alto)
    barra.dedo:SetHeight(math.max(24, alto * visiveis / #lista))
    barra:SetMinMaxValues(1, #lista)
    barra:SetValue(indice)
  end
end

function P.Desenhar()
  if not f:IsShown() then return end
  local M, v = ns.Mercado, ns.Mercado.Varrendo()
  titulo:SetText(modo == "inicio" and "Payday" or modo == "guia" and "Payday: vale ficar de olho" or modo == "fazer" and "Payday: itens que você pode criar" or modo == "anuncios" and "Payday: itens anunciados" or modo == "giro" and ns.Vendas.Titulo() or modo == "achados" and "Payday: para seu personagem" or modo == "ofertas" and "Payday: oportunidades de compra" or M.aberto and "Payday: o que você pode vender" or "Payday: sua bolsa")
  local filtra = modo == "ofertas"
  filtro:SetShown(filtra)
  filtro.texto:SetShown(filtra)
  explica:SetWidth(filtra and larga - 340 or LARGURA - 32)
  if filtra then
    local n = ns.Ofertas.Escondidas()
    filtro:SetChecked(ns.db.opcoes.mostrarNpc and true or false)
    filtro.texto:SetText("Mostrar itens vendidos por NPCs" .. (n > 0 and " (" .. n .. ")" or ""))
  end
  explica:SetText(modo == "ofertas" and ns.Ofertas.Frase() or (modo == "ofertas" or modo == "guia") and ns.Guia.Aviso() or EXPLICA[modo == "vender" and not M.aberto and "bolsa" or modo == "giro" and ns.Vendas.minhas and "vendas" or modo]
    .. (modo ~= "vender" and "" or ns.Banco.Quando() and " No fim, o banco." or " Abra o banco uma vez para eu guardar o que há lá."))
  if modo == "achados" then
    idade:SetText(ns.Achados.Situacao())
  elseif modo == "anuncios" then
    idade:SetText(ns.Anuncios.Situacao())
  elseif modo == "giro" then
    idade:SetText(ns.Vendas.Situacao())
  elseif modo == "fazer" then
    idade:SetText(ns.Fabrica.Situacao())
  elseif modo == "guia" and not v then
    idade:SetText(ns.Guia.Situacao())
  elseif modo == "ofertas" then
    idade:SetText("seu ouro: " .. ns.Dinheiro(GetMoney()) .. "   " .. ns.Ofertas.Situacao())
  elseif v then
    idade:SetText(("escaneando... %d itens"):format(v.itens))
  else
    idade:SetText("preços: " .. ns.Idade(M.Dados().quando))
  end

  if indice > #lista then indice = math.max(#lista, 1) end
  local g = Escolhido()
  vazio:SetShown(g == nil and modo ~= "inicio")
  DesenharInicio()
  if not g then
    if chegando then vazio:SetText("Abrindo...")
    elseif modo == "achados" then
      vazio:SetText(ns.Achados.Procurando() and "Procurando equipamento melhor que o seu. Leva até uns minutos."
        or ns.Achados.mensagem or "Escaneie para procurar equipamento melhor que o seu.")
    elseif modo == "anuncios" then vazio:SetText(ns.Anuncios.Vazio())
    elseif modo == "fazer" then vazio:SetText(ns.Fabrica.Vazio())
    elseif modo == "guia" then vazio:SetText(ns.Guia.Vazio())
    elseif modo == "giro" then vazio:SetText(ns.Vendas.Vazio())
    elseif modo == "ofertas" then
      vazio:SetText(ns.Ofertas.Ocupado() and "Procurando o que está barato e cabe no seu bolso. Leva até uns minutos."
        or ns.Ofertas.Vazio())
    elseif not M.aberto then vazio:SetText("Nada que dê para vender.")
    elseif not M.Dados().quando then vazio:SetText("Ainda não tenho os preços deste leilão. Escaneie para começar.")
    else vazio:SetText("Nada na sua bolsa pode ser anunciado.") end
  end
  DesenharCartao(g)

  if pendente then
    aviso:SetText("|cffffa040O jogo avisou: manutenção próxima pode devolver o anúncio e você perde o depósito. Confirmar de novo anuncia assim mesmo.|r")
  elseif postando then aviso:SetText("Enviando o anúncio...")
  elseif armado then
    aviso:SetText(("|cff60e060Confirmar: anunciar %dx por %s cada?|r Aperte de novo."):format(armado.qtd, ns.Dinheiro(armado.preco))
      .. (g and g.veredito.codigo == "guardar" and " |cffffa040A sugestão era guardar.|r" or "")
      .. (g and (ns.Compras.Resultado(g.itemID, armado.preco) or 0) < 0 and " |cffff6060Vai dar prejuízo.|r" or ""))
  else aviso:SetText(modo == "ofertas" and ns.Ofertas.Aviso() or modo == "anuncios" and ns.Anuncios.Aviso() or mensagem or "") end

  Arrumar(g)
  local colunas = COLUNAS[VariosValores() or modo == "giro" and ns.Vendas.minhas and "vendas" or modo]
  for i, t in ipairs(cabecalho) do t:SetText(g and colunas[i] or "") end
  Colunas()
  if indice <= topo then topo = indice - 1 end
  if indice > topo + visiveis then topo = indice - visiveis end
  topo = math.max(0, math.min(topo, #lista - visiveis))
  for i, l in ipairs(linhas) do
    local g = lista[topo + i]
    l:SetShown(g ~= nil and i <= visiveis)
    -- A lista andou com o mouse parado: a janelinha acompanha o item que ficou embaixo dele.
    local antes = l.item
    l.item = i <= visiveis and g or nil
    if GameTooltip:IsOwned(l) and (not antes or not l.item or antes.chave ~= l.item.chave) then Mostrar(l) end
    if g and i <= visiveis then
      local r = g.veredito or { leilao = g.preco or g.custo }
      local rotulo = ns.Veredito.ROTULO[r.codigo or "equipar"]
      l.fundo:SetShown(topo + i == indice)
      l.icone:SetTexture(g.info.icone)
      local compra = modo == "ofertas"
      -- Coluna mais estreita: a quantidade vem antes, para o nome longo não a esconder.
      l.npc:SetText(compra and ns.Ofertas.Npc(g.itemID) and "NPC" or "")
      l.nome:SetText(NomeDaLinha(g))
      l.preco:SetText(VariosValores() and "" or r.leilao and ns.Dinheiro(r.leilao) or "sem preço")
      local valores = VariosValores() and ValoresDaLinha(g)
      for n, t in ipairs(l.valores) do t:SetText(valores and valores[n] or "") end
      local m = g.melhora
      l.rotulo:SetText(not m and rotulo[1] or not m.link and "ESPAÇO VAZIO" or m.pct and m.pct <= 200 and "+" .. m.pct .. "%" or "MUITO MELHOR")
      l.rotulo:SetTextColor(rotulo[2], rotulo[3], rotulo[4])
      if modo == "anuncios" then
        local a = ns.Anuncios.ROTULO[g.r.codigo]
        if not g.preco then l.preco:SetText("só lance") end
        l.rotulo:SetText(a[1])
        l.rotulo:SetTextColor(a[2], a[3], a[4])
      end
      if modo == "fazer" then
        local a = ns.Fabrica.ROTULO[g.codigo]
        l.preco:SetText(g.lucro and ns.Fabrica.Valor(g.lucro) or "?")
        l.rotulo:SetText(a[1])
        l.rotulo:SetTextColor(a[2], a[3], a[4])
      end
      if modo == "guia" then
        local a = ns.Guia.ROTULO[g.codigo]
        l.rotulo:SetText(a[1])
        l.rotulo:SetTextColor(a[2], a[3], a[4])
      end
      if modo == "giro" then
        l.rotulo:SetText(g.rotulo)
        l.rotulo:SetTextColor(0.9, 0.9, 0.9)
      end
      if modo == "ofertas" then
        l.rotulo:SetText(ns.Ofertas.Rotulo(g))
        if g.antiga then l.rotulo:SetTextColor(0.6, 0.6, 0.6) else l.rotulo:SetTextColor(unpack(ns.Ofertas.COR[g.confianca])) end
      end
    end
  end

  Completar()

  local controle = ns.ModoControle()
  for i, b in ipairs(abas) do
    local alvo = ABAS[i][1]
    local atual = alvo == modo
    b.texto:SetText(alvo == "vender" and not M.aberto and "Bolsa" or ABAS[i][2])
    b.icone:SetTexture(ICONES .. (alvo == "vender" and not M.aberto and "INV_Misc_Bag_08" or ABAS[i][3]))
    b.icone:SetDesaturated(not Disponivel(alvo))
    b.icone:SetAlpha(atual and 1 or Disponivel(alvo) and 0.8 or 0.4)
    b.risca:SetShown(atual)
    if atual then
      b.fundo:SetColorTexture(0.9, 0.75, 0.36, 0.30)
      b.texto:SetTextColor(1, 0.90, 0.55)
    else
      b.fundo:SetColorTexture(1, 1, 1, 0.06)
      local c = Disponivel(alvo) and 0.85 or 0.40
      b.texto:SetTextColor(c, c, c)
    end
  end
  local antes, depois, linha1, linha2 = "", "", "", ""
  if controle then
    antes, depois = ns.Controle.DicasDasAbas()
    linha1, linha2 = ns.Controle.Dicas({ modo = modo, leilao = M.aberto, item = g ~= nil and not g.banco, varios = g ~= nil and (modo == "ofertas" and g.max or oferta and oferta.max or 1) > 1,
      armado = P.Armado() })
  end
  abaAntes:SetText(antes)
  abaDepois:SetText(depois)
  ajuda1:SetText(linha1)
  ajuda2:SetText(linha2)

  local x = 14
  for _, b in ipairs(botoes) do
    local nome = not controle and (M.aberto or (b.longe and modo == "giro")) and b.nomes[modo]
    b:SetShown(nome and true or false)
    if nome then
      if nome == "Suas vendas" and ns.Vendas.minhas then nome = "Mercado" end
      if b == botoes[1] and P.Armado() then nome = "Confirmar" end
      b:SetText(nome)
      b:ClearAllPoints()
      b:SetPoint("BOTTOMLEFT", x, 28)
      x = x + 96
    end
  end
end

---------------------------------------------------------------- oferta
local function Desarmar()
  armado, pendente = nil, nil
  ns.Ofertas.Cancelar()
  ns.Anuncios.Cancelar()
end

local function Local(g)
  -- A bolsa pode ter mudado: acha o item de novo antes de usar.
  local _, grupos = ns.LerBolsa()
  local atual = grupos[g.chave]
  if not atual or not atual.bolsa then return nil end
  local loc = ItemLocation:CreateFromBagAndSlot(atual.bolsa, atual.espaco)
  if not C_Item.DoesItemExist(loc) then return nil end
  return loc, atual
end

local function EhCommodity(loc)
  return C_AuctionHouse.GetItemCommodityStatus(loc) == Enum.ItemCommodityStatus.Commodity
end

local function CalcularDeposito(o, loc)
  if o.commodity then
    o.deposito = C_AuctionHouse.CalculateCommodityDeposit(o.itemID, ns.db.opcoes.duracao, o.qtd)
  else
    o.deposito = C_AuctionHouse.CalculateItemDeposit(loc, ns.db.opcoes.duracao, o.qtd)
  end
end

local function Preparar(g)
  Desarmar()
  oferta = nil
  ns.Mercado.CancelarConsulta()
  if not g or g.banco or modo ~= "vender" or not ns.Mercado.aberto or postando then return end
  local loc = Local(g)
  if not loc then
    mensagem = "Este item está em uso. Tente de novo em instantes."
    return
  end
  local commodity = EhCommodity(loc)
  local max = commodity and math.min(g.total, C_AuctionHouse.GetAvailablePostCount(loc) or g.total) or 1
  local o = {
    chave = g.chave, itemID = g.itemID, commodity = commodity, max = max,
    -- Equipamento sai um por vez: cada venda tem a sua confirmação.
    qtd = commodity and math.max(1, math.min(max, g.veredito.anunciar or max)) or 1,
    preco = Arredondar(g.veredito.leilao or math.max(g.info.vendedor * 1.5, 1)), estado = "conferindo",
  }
  oferta = o
  CalcularDeposito(o, loc)
  -- Durante o scan o servidor está ocupado; a consulta acontece quando ele termina.
  if ns.Mercado.Varrendo() then return end
  -- Espera um pouco: quem desce a lista rápido não gasta uma consulta por item.
  C_Timer.After(0.3, function()
    if oferta ~= o or not ns.Mercado.aberto or ns.Mercado.Varrendo() then return end
    local aqui = Local(g)
    if not aqui then return end
    ns.Mercado.Consultar(g, aqui, function(resposta)
      if oferta ~= o then return end
      if resposta.preco then
        o.estado, o.ignorado = "aovivo", resposta.ignorado
        o.meu, o.parede = resposta.meu, resposta.parede
        if not o.ajustado then o.preco = Arredondar(resposta.preco) end
        g.veredito = ns.Veredito.Avaliar(g.itemID, g.info, g.vinculado, g.total)
      else
        o.estado, o.vazio = "scan", not resposta.falhou
      end
      Desarmar()
      P.Desenhar()
    end)
  end)
end

-- Com o escolhido já conferido, confiro os outros da bolsa, um de cada vez, para a lista ter o
-- sugerido e o maior. Para enquanto algo está armado, para não ocupar o leilão na hora de anunciar.
local marcado
function Completar()
  local M = ns.Mercado
  local function Pode() return modo == "vender" and M.aberto and f:IsShown() end
  if marcado or not Pode() then return end
  local falta
  for _, g in ipairs(lista) do if not g.banco and M.FaltaConferir(g) then falta = true break end end
  if not falta then return end
  marcado = true
  C_Timer.After(0.5, function()
    marcado = nil
    if not Pode() or M.Varrendo() or M.Consultando() or postando or P.Armado() or (oferta and oferta.estado == "conferindo") then return end
    for _, g in ipairs(lista) do
      local loc = not g.banco and M.FaltaConferir(g) and Local(g)
      if loc then
        M.Consultar(g, loc, function(resposta)
          if resposta.preco then g.veredito = ns.Veredito.Avaliar(g.itemID, g.info, g.vinculado, g.total) end
          P.Desenhar()
        end)
        return
      end
    end
  end)
end

---------------------------------------------------------------- lista
local NO_LEILAO = { anunciar = 1, scan = 2, vender = 3, nada = 4, esperar = 5, guardar = 6, equipar = 7 }
function P.Recarregar()
  if not ns.db then return end
  if modo == "inicio" then
    lista = {}
    P.Desenhar()
    return
  end
  if modo == "giro" or modo == "anuncios" or modo == "fazer" or modo == "guia" then
    local antes = Escolhido()
    lista = modo == "giro" and ns.Vendas.Lista() or modo == "fazer" and ns.Fabrica.Lista() or modo == "guia" and ns.Guia.Lista() or ns.Anuncios.Lista()
    if modo == "anuncios" and not mexeu then indice, antes = 1, nil end
    for i, g in ipairs(lista) do
      if antes and g.chave == antes.chave then indice = i break end
    end
    P.Desenhar()
    return
  end
  if modo == "ofertas" then
    ns.Ofertas.Abrir()
    local antes = Escolhido()
    lista = {}
    for _, o in ipairs(ns.Ofertas.lista) do
      if not ns.Ofertas.Escondida(o) then
        lista[#lista + 1] = o
        if antes and o.chave == antes.chave then indice = #lista end
      end
    end
    P.Desenhar()
    return
  end
  if modo == "achados" then
    lista = ns.Achados.lista
    P.Desenhar()
    return
  end
  local antes = Escolhido()
  local nova = {}
  for _, g in ipairs((ns.LerBolsa())) do
    g.veredito = ns.Veredito.Avaliar(g.itemID, g.info, g.vinculado, g.total)
    local entra = ns.Veredito.Vendavel(g.itemID, g.info, g.vinculado)
    if entra and ns.Mercado.aberto then
      -- Entra tudo o que o leilão aceita: o selo diz o que compensa, e a escolha é do jogador.
      entra = g.bolsa and C_AuctionHouse.IsSellItemValid(ItemLocation:CreateFromBagAndSlot(g.bolsa, g.espaco), false)
    end
    if entra then nova[#nova + 1] = g end
  end
  local ordem = ns.Veredito.ORDEM
  table.sort(nova, function(a, b)
    local oa, ob = ordem[a.veredito.codigo], ordem[b.veredito.codigo]
    -- No leilão, o que é melhor guardar ou equipar fica no fim, para não ser vendido sem querer.
    if ns.Mercado.aberto then oa, ob = NO_LEILAO[a.veredito.codigo], NO_LEILAO[b.veredito.codigo] end
    if oa ~= ob then return oa < ob end
    local va = (a.veredito.leilao or a.info.vendedor) * a.total
    local vb = (b.veredito.leilao or b.info.vendedor) * b.total
    if va ~= vb then return va > vb end
    return tostring(a.chave) < tostring(b.chave)
  end)
  for _, g in ipairs(ns.Banco.Lista()) do nova[#nova + 1] = g end
  lista = nova
  if antes then
    for i, g in ipairs(lista) do
      if g.chave == antes.chave then indice = i break end
    end
  end
  if indice > #lista then indice = math.max(#lista, 1) end
  -- Mantém o preço já conferido se o item e a quantidade não mudaram.
  local g = Escolhido()
  if not g or not oferta or oferta.chave ~= g.chave or not antes or antes.total ~= g.total then Preparar(g) end
  P.Desenhar()
end

---------------------------------------------------------------- ações
-- Algo espera o segundo aperto.
function P.Armado() return (pendente or armado or ns.Ofertas.Armada() or ns.Anuncios.Armada()) and true or false end

-- O que cada aba busca no leilão ao ser aberta.
local function Comecar()
  chegando = nil
  if modo == "achados" and not ns.Achados.quando and not ns.Achados.Procurando() then ns.Achados.Procurar() end
  if modo == "ofertas" then ns.Ofertas.Procurar() end
  if modo == "anuncios" then ns.Anuncios.Entrar() end
end

function P.Abrir()
  if f:IsShown() then return end
  if InCombatLockdown() then
    ns.Diga("em combate não dá. Tente depois da luta.")
    return
  end
  mensagem, indice, topo, oferta, mexeu = nil, 1, 0, nil, nil
  f:Show()
  Comecar()
  P.Recarregar()
end

function P.Fechar()
  if P.Armado() then -- B primeiro cancela o que está armado
    Desarmar()
    P.Desenhar()
    return
  end
  f:Hide()
end

function P.Alternar()
  if f:IsShown() then f:Hide() else P.Abrir() end
end

function P.Escolher(i)
  if postando or ns.Ofertas.Comprando() or ns.Anuncios.Retirando() or not lista[i] or i == indice then return end
  indice, mensagem, mexeu = i, nil, true
  Preparar(Escolhido())
  P.Desenhar()
end

function P.Mover(passo)
  if #lista == 0 then return end
  P.Escolher((indice - 1 + passo) % #lista + 1)
end

function P.Preco(sinal)
  if not oferta or postando then return end
  Desarmar()
  local passo = math.max(C_AuctionHouse.SupportsCopperValues() and 1 or 100, math.floor(oferta.preco * 0.05))
  oferta.preco = Arredondar(oferta.preco + sinal * passo)
  oferta.ajustado = true
  P.Desenhar()
end

function P.Quantidade(sinal)
  if modo == "giro" then
    ns.Vendas.porUnidade = not ns.Vendas.porUnidade
    indice, topo, lista = 1, 0, {}
    return P.Recarregar()
  end
  if modo == "ofertas" then
    mensagem = ns.Ofertas.Quantidade(Escolhido(), sinal)
    P.Desenhar()
    return
  end
  if not oferta or postando then return end
  Desarmar()
  if oferta.max > 1 then
    local passo = oferta.max > 20 and 5 or 1
    oferta.qtd = math.max(1, math.min(oferta.max, oferta.qtd + sinal * passo))
    local loc = Local(Escolhido())
    if loc then CalcularDeposito(oferta, loc) end
    mensagem = nil
  else
    mensagem = "Este item sai um por vez."
  end
  P.Desenhar()
end

function P.Duracao()
  if modo == "giro" then
    ns.Vendas.minhas = not ns.Vendas.minhas
    indice, topo, lista = 1, 0, {}
    return P.Recarregar()
  end
  if modo == "ofertas" then -- mostra ou esconde o que NPC vende
    if ns.Ofertas.Comprando() then return P.Desenhar() end
    Desarmar()
    ns.db.opcoes.mostrarNpc = not ns.db.opcoes.mostrarNpc
    indice, topo, lista, mensagem = 1, 0, {}, nil
    return P.Recarregar()
  end
  if postando or modo ~= "vender" or not ns.Mercado.aberto then return end
  Desarmar()
  ns.db.opcoes.duracao = ns.db.opcoes.duracao % 3 + 1
  if oferta then
    local loc = Local(Escolhido())
    if loc then CalcularDeposito(oferta, loc) end
  end
  P.Desenhar()
end

-- Abre uma aba. passando = veio pelo controle, que pode só estar a caminho de outra.
function P.IrPara(alvo, passando)
  if postando or ns.Ofertas.Comprando() or ns.Anuncios.Retirando() then return end
  if not Disponivel(alvo) then
    ns.Diga("essa aba funciona com o leilão aberto.")
    return
  end
  P.Abrir()
  if not f:IsShown() or modo == alvo then return end
  Desarmar()
  ns.Mercado.CancelarConsulta()
  if modo == "ofertas" then ns.Ofertas.Pausar() end
  if modo == "anuncios" then ns.Anuncios.Pausar() end
  modo = alvo
  if modo ~= "achados" then ns.Achados.Parar() end
  mensagem, oferta, indice, topo, mexeu = nil, nil, 1, 0, nil
  lista = {}
  if passando then
    local esta = {}
    chegando = esta
    C_Timer.After(0.4, function()
      if chegando ~= esta or not f:IsShown() then return end
      Comecar()
      P.Recarregar()
    end)
  else
    Comecar()
  end
  P.Recarregar()
end

-- Comandos e atalhos: repetir o mesmo volta para a primeira aba.
function P.TrocarModo(alvo)
  P.IrPara(f:IsShown() and modo == alvo and "inicio" or alvo)
end

-- LT e RT: aba anterior e próxima, pulando as que não funcionam aqui.
function P.Aba(passo)
  local i = 1
  for n, a in ipairs(ABAS) do if a[1] == modo then i = n end end
  repeat i = (i - 1 + passo) % #ABAS + 1 until Disponivel(ABAS[i][1])
  P.IrPara(ABAS[i][1], true)
end

function P.AnunciosMudou(texto)
  if modo ~= "anuncios" or not f:IsShown() then return end
  if texto then mensagem = texto end
  P.Recarregar()
end

function P.InicioMudou()
  if modo == "inicio" and f:IsShown() then P.Desenhar() end
end

function P.BancoMudou()
  if modo == "vender" and f:IsShown() and not postando then P.Recarregar() end
end

function P.AchadosMudou()
  if modo == "achados" and f:IsShown() then P.Recarregar() end
end

function P.OfertasMudou(texto)
  if modo ~= "ofertas" or not f:IsShown() then return end
  if texto then mensagem = texto end
  P.Recarregar()
end

function P.Escanear()
  if postando then return end
  chegando = nil
  if modo == "achados" then return ns.Achados.Procurar() end
  if modo == "anuncios" then
    mensagem = not ns.Mercado.aberto and "Para conferir os preços, abra o leilão." or nil
    ns.Anuncios.Atualizar(true)
    P.Desenhar()
    return
  end
  if modo == "ofertas" then
    mensagem = nil
    ns.Ofertas.Procurar(true)
    P.Desenhar()
    return
  end
  ns.Mercado.Escanear()
  P.Desenhar()
end

local function Resultado(texto)
  postando = nil
  mensagem = texto
  ns.Log(texto)
  oferta = nil
  P.Recarregar()
end

-- Só roda dentro de um aperto de botão: o jogo recusa anúncio feito sem o jogador.
local function Anunciar(a)
  local g = Escolhido()
  local loc, atual = Local(g)
  local motivo
  if not loc then motivo = "Não achei o item na bolsa."
  elseif atual.total < a.qtd then motivo = "A quantidade na bolsa mudou. Confira e tente de novo."
  elseif not C_AuctionHouse.IsSellItemValid(loc, false) then motivo = "O leilão não aceita este item."
  elseif not C_AuctionHouse.IsThrottledMessageSystemReady() then motivo = "O leilão está ocupado. Aperte de novo em instantes."
  elseif a.deposito and a.deposito > GetMoney() then motivo = "Falta dinheiro para o depósito." end
  if motivo then
    Desarmar()
    mensagem = motivo
    P.Desenhar()
    return
  end

  local envio = { loc = loc, duracao = a.duracao, qtd = a.qtd, preco = a.preco, commodity = a.commodity, nome = g.info.nome,
    itemID = g.itemID, link = g.link, deposito = a.deposito }
  Desarmar()
  -- Marca antes de chamar: a resposta pode chegar ainda dentro da chamada.
  postando = envio
  local precisaConfirmar
  if a.commodity then
    precisaConfirmar = C_AuctionHouse.PostCommodity(loc, a.duracao, a.qtd, a.preco)
  else
    precisaConfirmar = C_AuctionHouse.PostItem(loc, a.duracao, a.qtd, nil, a.preco)
  end
  ns.Log(("anuncio: item %d x%d a %d, duracao %d"):format(g.itemID, a.qtd, a.preco, a.duracao))
  if precisaConfirmar then
    postando, pendente = nil, envio
  elseif postando == envio then
    P.Vigiar(envio)
  end
  P.Desenhar()
end

function P.Vigiar(envio)
  C_Timer.After(12, function()
    if postando == envio then
      Resultado("O leilão não respondeu. Veja na aba Leilões se o anúncio entrou antes de repetir.")
    end
  end)
end

-- 1º aperto: arma e mostra o que vai ser anunciado. 2º aperto: anuncia.
function P.Confirmar()
  if modo == "giro" or modo == "fazer" or modo == "inicio" or modo == "guia" then
    mensagem = modo == "guia" and "Esta lista é para ficar de olho. Para comprar, use Oportunidades de compra." or modo == "inicio" and "Escolha uma aba para comprar ou vender." or modo == "fazer" and "Para fazer o item, abra a janela da profissão." or "Esta tela só mostra as vendas."
    P.Desenhar()
    return
  end
  if modo == "anuncios" and f:IsShown() then
    mexeu = true
    mensagem = ns.Anuncios.Confirmar(Escolhido())
    P.Desenhar()
    return
  end
  if not ns.Mercado.aberto or postando or not f:IsShown() then return end
  if modo == "ofertas" then
    mensagem = ns.Ofertas.Confirmar(Escolhido())
    P.Desenhar()
    return
  end
  if modo == "achados" then
    mensagem = ns.Achados.Favoritar(Escolhido())
    P.Desenhar()
    return
  end
  if pendente then
    local e = pendente
    pendente, postando = nil, e
    if e.commodity then C_AuctionHouse.ConfirmPostCommodity(e.loc, e.duracao, e.qtd, e.preco)
    else C_AuctionHouse.ConfirmPostItem(e.loc, e.duracao, e.qtd, nil, e.preco) end
    if postando == e then P.Vigiar(e) end
    P.Desenhar()
    return
  end
  if Escolhido() and Escolhido().banco then
    mensagem = "Este está no banco. Retire de lá para anunciar."
    P.Desenhar()
    return
  end
  if not oferta then return end
  if ns.Mercado.Varrendo() then
    mensagem = "Espere o scan terminar."
  elseif oferta.estado == "scan" and not oferta.ajustado and not Escolhido().veredito.leilao and Escolhido().info.vendedor == 0 then
    mensagem = "Não tenho nenhum preço de referência para este item. Anuncie pela janela do jogo."
  elseif oferta.estado == "conferindo" then
    mensagem = "Conferindo o preço atual. Aperte de novo em instantes."
  elseif armado then
    if GetTime() - armado.em < 0.4 then return end -- toque duplo sem querer
    Anunciar(armado)
    return
  else
    mensagem = nil
    armado = { em = GetTime(), qtd = oferta.qtd, preco = oferta.preco, commodity = oferta.commodity,
               duracao = ns.db.opcoes.duracao, deposito = oferta.deposito }
  end
  P.Desenhar()
end

---------------------------------------------------------------- respostas do jogo
ns.Ouvir("AUCTION_HOUSE_AUCTION_CREATED", function(id)
  if not postando and ns.Mercado.aberto then -- anunciado pela janela do jogo
    C_Timer.After(1, function() ns.Anuncios.Atualizar(modo == "anuncios" and f:IsShown()) end)
  end
  if postando then
    if id then ns.Anuncios.Anunciei(id, postando) end
    Resultado(("Anunciado: %dx %s por %s cada."):format(postando.qtd, postando.nome, ns.Dinheiro(postando.preco)))
  end
end)
ns.Ouvir("AUCTION_HOUSE_SHOW_ERROR", function(erro)
  if postando then
    local texto = AuctionHouseUtil and AuctionHouseUtil.GetErrorText and AuctionHouseUtil.GetErrorText(erro)
    Resultado("O leilão recusou: " .. (texto or ("erro " .. tostring(erro))))
  end
end)
ns.Ouvir("AUCTION_HOUSE_POST_ERROR", function()
  pendente = nil
  if postando then Resultado("O leilão recusou o anúncio por causa da manutenção.") else P.Desenhar() end
end)

local marcada
ns.Ouvir("BAG_UPDATE_DELAYED", function()
  if marcada or not f:IsShown() then return end
  marcada = true
  C_Timer.After(0.2, function()
    marcada = nil
    if f:IsShown() and not postando then P.Recarregar() end
  end)
end)
ns.Ouvir("GET_ITEM_INFO_RECEIVED", function()
  if marcada or not f:IsShown() then return end
  marcada = true
  C_Timer.After(0.5, function()
    marcada = nil
    if f:IsShown() and not postando then P.Recarregar() end
  end)
end)

ns.Mercado.aoMudar = function(oque)
  if oque == "abriu" then
    -- Guarda a lista de anúncios em toda visita, mesmo sem abrir a tela dela.
    C_Timer.After(1.5, function() ns.Anuncios.Atualizar(modo == "anuncios" and f:IsShown()) end)
    if ns.db.opcoes.abrirNoLeilao then
      if f:IsShown() then P.Recarregar() else P.Abrir() end
    end
  elseif oque == "fechou" then
    Desarmar()
    postando, oferta = nil, nil
    modo, lista = "inicio", {}
    f:Hide()
  elseif oque == "varredura" then
    oferta = nil
    if modo == "anuncios" and f:IsShown() then ns.Anuncios.Entrar() end
    if f:IsShown() then P.Recarregar() end
  else
    P.Desenhar()
  end
  ns.Controle.Atualizar()
end

f:SetScript("OnHide", function()
  for _, l in ipairs(linhas) do if GameTooltip:IsOwned(l) then GameTooltip:Hide() end end
  chegando = nil
  Desarmar()
  ns.Ofertas.Pausar()
  ns.Anuncios.Pausar()
  if not ns.Mercado.aberto then modo = "inicio" end
  ns.Mercado.CancelarConsulta()
  ns.Controle.Atualizar()
end)
f:SetScript("OnShow", function()
  -- Se a tela for menor que o painel, ele encolhe para caber inteiro.
  escala = math.min(1, (UIParent:GetHeight() - 12) / (FIXO + LINHAS_MIN * ALTURA), (UIParent:GetWidth() - 12) / LARGURA)
  f:SetScale(escala)
  local tela = UIParent:GetHeight() / escala
  cabem = math.max(LINHAS_MIN, math.min(LINHAS_MAX, math.floor((tela - 12 - FIXO) / ALTURA)))
  if f:IsUserPlaced() then Prender()
  else
    f:ClearAllPoints()
    f:SetPoint("TOP", UIParent, "TOP", 0, -(tela - FIXO - cabem * ALTURA) / 2)
  end
  ns.Controle.Atualizar()
end)
-- Largou o mouse e pegou o controle (ou o contrário) com o painel aberto.
ns.Ouvir("INPUT_DEVICE_INTERFACE_TRANSITION", function()
  ns.Controle.Atualizar()
  C_Timer.After(0, P.Desenhar)
end)

-- Painel: a lista da bolsa com veredito e, no leilão, os itens para anunciar.
-- Todas as ações são funções sem mouse, chamadas pelo controle, por atalhos ou por macros.
local _, ns = ...
local P = {}
ns.Painel = P

local LINHAS, ALTURA = 8, 30
local HORAS = { "2 horas", "8 horas", "24 horas" }

local lista, indice, topo = {}, 1, 0
local oferta      -- anúncio em preparo do item escolhido: { chave, qtd, max, preco, estado }
local armado      -- cópia da oferta depois do 1º aperto; o 2º aperto anuncia exatamente isto
local postando    -- anúncio enviado, esperando a resposta do servidor
local pendente    -- o jogo pediu confirmação extra (aviso de manutenção)
local mensagem
local modo = "vender" -- vender | achados | ofertas | giro (achados e ofertas só no leilão)
function P.Modo() return modo end

---------------------------------------------------------------- janela
local f = CreateFrame("Frame", "PaydayPainel", UIParent, "BackdropTemplate")
P.quadro = f
f:SetSize(560, 556)
f:SetPoint("CENTER", 0, 20)
f:SetFrameStrata("DIALOG")
f:SetClampedToScreen(true)
f:EnableMouse(true)
f:SetMovable(true)
f:RegisterForDrag("LeftButton")
f:SetScript("OnDragStart", f.StartMoving)
f:SetScript("OnDragStop", f.StopMovingOrSizing)
f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
f:SetBackdropColor(0.06, 0.05, 0.04, 1)
f:SetBackdropBorderColor(0.9, 0.75, 0.36, 0.8)
f:Hide()

local function Texto(pai, fonte, ponto, x, y, largura, alinhar)
  local t = pai:CreateFontString(nil, "OVERLAY", fonte)
  t:SetPoint(ponto, x, y)
  t:SetWidth(largura)
  t:SetJustifyH(alinhar or "LEFT")
  return t
end

local titulo = Texto(f, "GameFontNormalLarge", "TOPLEFT", 14, -12, 300)
local idade = Texto(f, "GameFontHighlightSmall", "TOPRIGHT", -40, -16, 230, "RIGHT")

local fechar = CreateFrame("Button", nil, f, "UIPanelCloseButton")
fechar:SetPoint("TOPRIGHT", 0, 0)
fechar:SetScript("OnClick", function() P.Fechar() end)

local linhas = {}
for i = 1, LINHAS do
  local l = CreateFrame("Button", nil, f)
  l:SetSize(536, ALTURA)
  l:SetPoint("TOPLEFT", 12, -40 - (i - 1) * ALTURA)
  l.fundo = l:CreateTexture(nil, "BACKGROUND")
  l.fundo:SetAllPoints()
  l.fundo:SetColorTexture(0.9, 0.75, 0.36, 0.22)
  l.icone = l:CreateTexture(nil, "ARTWORK")
  l.icone:SetSize(24, 24)
  l.icone:SetPoint("LEFT", 4, 0)
  l.nome = Texto(l, "GameFontHighlight", "LEFT", 34, 0, 230)
  l.nome:SetWordWrap(false)
  l.preco = Texto(l, "GameFontHighlight", "LEFT", 268, 0, 130, "RIGHT")
  l.rotulo = Texto(l, "GameFontNormalSmall", "RIGHT", -6, 0, 124, "RIGHT")
  l:SetScript("OnClick", function() P.Escolher(topo + i) end)
  linhas[i] = l
end

local vazio = Texto(f, "GameFontHighlight", "TOP", 0, -130, 460, "CENTER")
local detalhe = Texto(f, "GameFontHighlight", "TOPLEFT", 16, -290, 528)
detalhe:SetSpacing(4)
detalhe:SetJustifyV("TOP")
local aviso = Texto(f, "GameFontNormal", "BOTTOMLEFT", 16, 62, 528)
local ajuda = Texto(f, "GameFontHighlightSmall", "BOTTOMLEFT", 16, 40, 528)

-- Botões para quem está no mouse; no controle aparecem as dicas no lugar.
local botoes = {}
for i, b in ipairs({ { "Anunciar", "Confirmar" }, { "Escanear", "Escanear" }, { "Preço -", "Preco", -1 }, { "Preço +", "Preco", 1 },
  { "Qtd -", "Quantidade", -1 }, { "Qtd +", "Quantidade", 1 }, { "Duração", "Duracao" }, { "Achados", "TrocarModo", "achados" }, { "Compras", "TrocarModo", "ofertas" }, { "Vendidos", "TrocarModo", "giro" } }) do
  local botao = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  local tela = i - 8 -- os três últimos trocam de tela e ficam na linha de cima
  botao:SetSize(tela >= 0 and 120 or 74, 24)
  botao:SetPoint("BOTTOMLEFT", 12 + (tela >= 0 and tela * 124 or (i - 1) * 76), tela >= 0 and 36 or 10)
  botao:SetText(b[1])
  botao:SetScript("OnClick", function() P[b[2]](b[3]) end)
  botoes[i] = botao
end

---------------------------------------------------------------- desenho
local function Escolhido() return lista[indice] end

local function TextoDetalhe(g)
  if modo == "achados" then return ns.Achados.Detalhe(g) end
  if modo == "ofertas" then return ns.Ofertas.Detalhe(g) end
  if modo == "giro" then return ns.Vendas.Detalhe(g) end
  local r = g.veredito
  local t = { g.link or g.info.nome, r.motivo }
  local vendedor = r.vendedor > 0 and ns.Dinheiro(r.vendedor) or "não compra"
  if not ns.Mercado.aberto or not r.anunciar then
    t[#t + 1] = ("Leilão: %s   Vendedor: %s   Você tem: %d"):format(
      r.leilao and ns.Dinheiro(r.leilao) or "sem preço", vendedor, g.total)
    return table.concat(t, "\n")
  end
  local o = oferta
  if not o or o.chave ~= g.chave then return table.concat(t, "\n") end
  local fonte = o.estado == "conferindo" and "conferindo os anúncios agora..."
    or o.estado == "scan" and "preço do último scan"
    or o.ajustado and "preço ajustado por você"
    or ("1 cobre abaixo do menor anúncio" .. (o.ignorado and o.ignorado > 0 and ", ignorando um perdido muito barato" or ""))
  if o.estado == "aovivo" and o.meu and not o.ajustado then fonte = "igual ao seu próprio anúncio" end
  t[#t + 1] = ("Preço sugerido: %s cada   (%s)"):format(ns.Dinheiro(o.preco), fonte)
  t[#t + 1] = ("Quantidade: %d de %d   Duração: %s   Vendedor paga: %s"):format(o.qtd, g.total, HORAS[ns.db.opcoes.duracao], vendedor)
  local bruto = o.preco * o.qtd
  t[#t + 1] = ("Se vender, você recebe cerca de %s   Depósito agora: %s"):format(
    ns.Dinheiro(bruto * (1 - ns.Mercado.TAXA)), o.deposito and ns.Dinheiro(o.deposito) or "?")
  if o.preco * (1 - ns.Mercado.TAXA) <= r.vendedor then
    t[#t + 1] = "|cffff6060Neste preço o vendedor paga igual ou mais.|r"
  end
  return table.concat(t, "\n")
end

function P.Desenhar()
  if not f:IsShown() then return end
  local M, v = ns.Mercado, ns.Mercado.Varrendo()
  titulo:SetText(modo == "giro" and ns.Vendas.Titulo() or modo == "achados" and "Payday: achados para você" or modo == "ofertas" and "Payday: oportunidades de compra" or M.aberto and "Payday: vale anunciar" or "Payday: sua bolsa")
  if modo == "achados" then
    idade:SetText(ns.Achados.Situacao())
  elseif modo == "giro" then
    idade:SetText(ns.Vendas.Situacao())
  elseif modo == "ofertas" then
    idade:SetText("seu ouro: " .. ns.Dinheiro(GetMoney()) .. "   " .. ns.Ofertas.Situacao())
  elseif v then
    idade:SetText(("escaneando... %d itens"):format(v.itens))
  else
    idade:SetText("preços: " .. ns.Idade(M.Dados().quando))
  end

  if indice > #lista then indice = math.max(#lista, 1) end
  if indice <= topo then topo = indice - 1 end
  if indice > topo + LINHAS then topo = indice - LINHAS end
  topo = math.max(0, math.min(topo, #lista - LINHAS))
  for i, l in ipairs(linhas) do
    local g = lista[topo + i]
    l:SetShown(g ~= nil)
    if g then
      local r = g.veredito or { leilao = g.preco or g.custo }
      local rotulo = ns.Veredito.ROTULO[r.codigo or "equipar"]
      l.fundo:SetShown(topo + i == indice)
      l.icone:SetTexture(g.info.icone)
      l.nome:SetText((g.link or g.info.nome) .. (modo == "ofertas" and g.qtd > 1 and " x" .. g.qtd or g.total > 1 and " x" .. g.total or ""))
      l.preco:SetText(r.leilao and ns.Dinheiro(r.leilao) or "sem preço")
      local m = g.melhora
      l.rotulo:SetText(not m and rotulo[1] or not m.link and "ESPAÇO VAZIO" or m.pct and m.pct <= 200 and "+" .. m.pct .. "%" or "MUITO MELHOR")
      l.rotulo:SetTextColor(rotulo[2], rotulo[3], rotulo[4])
      if modo == "giro" then
        l.rotulo:SetText(g.rotulo)
        l.rotulo:SetTextColor(0.9, 0.9, 0.9)
      end
      if modo == "ofertas" then
        l.rotulo:SetText(ns.Ofertas.Rotulo(g))
        l.rotulo:SetTextColor(unpack(ns.Ofertas.COR[g.confianca]))
      end
    end
  end

  local g = Escolhido()
  vazio:SetShown(g == nil)
  if not g then
    if modo == "achados" then
      vazio:SetText(ns.Achados.Procurando() and "Procurando equipamento melhor que o seu. Leva até uns minutos."
        or ns.Achados.mensagem or "Escaneie para procurar equipamento melhor que o seu.")
    elseif modo == "giro" then vazio:SetText(ns.Vendas.Vazio())
    elseif modo == "ofertas" then
      vazio:SetText(ns.Ofertas.Ocupado() and "Procurando o que está barato e cabe no seu bolso. Leva até uns minutos."
        or ns.Ofertas.mensagem or "Escaneie para procurar oportunidades de compra.")
    elseif not M.aberto then vazio:SetText("Nada na bolsa para avaliar.")
    elseif not M.Dados().quando then vazio:SetText("Ainda não tenho os preços deste leilão. Escaneie para começar.")
    else vazio:SetText("Nada na bolsa vale a pena anunciar agora.") end
  end
  detalhe:SetText(g and TextoDetalhe(g) or "")

  if pendente then
    aviso:SetText("|cffffa040O jogo avisou: manutenção próxima pode devolver o anúncio e você perde o depósito. Confirmar de novo anuncia assim mesmo.|r")
  elseif postando then aviso:SetText("Enviando o anúncio...")
  elseif armado then
    aviso:SetText(("|cff60e060Confirmar: anunciar %dx por %s cada?|r Aperte de novo."):format(armado.qtd, ns.Dinheiro(armado.preco)))
  else aviso:SetText(modo == "ofertas" and ns.Ofertas.Aviso() or mensagem or "") end

  local controle = ns.ModoControle()
  for i, b in ipairs(botoes) do
    b:SetShown(not controle and (M.aberto or i == 10 or (modo == "giro" and (i == 6 or i == 7))))
  end
  botoes[6]:SetText(modo == "giro" and "Ordem" or "Qtd +")
  botoes[7]:SetText(modo ~= "giro" and "Duração" or ns.Vendas.minhas and "Mercado" or "Suas")
  botoes[10]:SetText(modo == "giro" and "Vendas" or "Vendidos")
  botoes[1]:SetText(modo == "achados" and "Favorito" or modo == "ofertas" and "Comprar" or "Anunciar")
  botoes[2]:SetText(modo == "achados" and "Procurar" or "Escanear")
  botoes[8]:SetText(modo == "achados" and "Vendas" or "Achados")
  botoes[9]:SetText(modo == "ofertas" and "Vendas" or "Compras")
  ajuda:SetText(controle and ns.Controle.Dicas(M.aberto, modo) or "")
end

---------------------------------------------------------------- oferta
local function Desarmar()
  armado, pendente = nil, nil
  ns.Ofertas.Cancelar()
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

local function Arredondar(preco)
  if C_AuctionHouse.SupportsCopperValues() then return math.max(1, math.floor(preco)) end
  return math.max(100, math.ceil(preco / 100) * 100)
end

local function Preparar(g)
  Desarmar()
  oferta = nil
  ns.Mercado.CancelarConsulta()
  if not g or modo ~= "vender" or not ns.Mercado.aberto or postando then return end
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
        o.meu = resposta.meu
        if not o.ajustado then o.preco = Arredondar(resposta.preco) end
      else
        o.estado = "scan"
      end
      Desarmar()
      P.Desenhar()
    end)
  end)
end

---------------------------------------------------------------- lista
function P.Recarregar()
  if not ns.db then return end
  if modo == "giro" then
    local antes = Escolhido()
    lista = ns.Vendas.Lista()
    for i, g in ipairs(lista) do
      if antes and g.chave == antes.chave then indice = i break end
    end
    P.Desenhar()
    return
  end
  if modo == "ofertas" then
    local antes = Escolhido()
    lista = {}
    for i, o in ipairs(ns.Ofertas.lista) do
      lista[i] = o
      if o == antes then indice = i end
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
    local entra = true
    if ns.Mercado.aberto then
      entra = g.veredito.anunciar and g.bolsa
        and C_AuctionHouse.IsSellItemValid(ItemLocation:CreateFromBagAndSlot(g.bolsa, g.espaco), false)
    end
    if entra then nova[#nova + 1] = g end
  end
  local ordem = ns.Veredito.ORDEM
  table.sort(nova, function(a, b)
    local oa, ob = ordem[a.veredito.codigo], ordem[b.veredito.codigo]
    -- No leilão, o que é melhor para você fica no fim, para não ser vendido sem querer.
    if oa ~= ob then return (oa < ob) ~= ns.Mercado.aberto end
    local va = (a.veredito.leilao or a.info.vendedor) * a.total
    local vb = (b.veredito.leilao or b.info.vendedor) * b.total
    if va ~= vb then return va > vb end
    return tostring(a.chave) < tostring(b.chave)
  end)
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
function P.Abrir()
  if f:IsShown() then return end
  if InCombatLockdown() then
    ns.Diga("em combate não dá. Tente depois da luta.")
    return
  end
  mensagem, indice, topo, oferta = nil, 1, 0, nil
  f:Show()
  if modo == "ofertas" then ns.Ofertas.Procurar() end
  P.Recarregar()
end

function P.Fechar()
  if pendente or armado or ns.Ofertas.Armada() then -- B primeiro cancela o que está armado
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
  if postando or ns.Ofertas.Comprando() or not lista[i] or i == indice then return end
  indice, mensagem = i, nil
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
  if postando or modo ~= "vender" or not ns.Mercado.aberto then return end
  Desarmar()
  ns.db.opcoes.duracao = ns.db.opcoes.duracao % 3 + 1
  if oferta then
    local loc = Local(Escolhido())
    if loc then CalcularDeposito(oferta, loc) end
  end
  P.Desenhar()
end

-- Vai para achados ou ofertas; repetir volta às vendas. A primeira visita já procura.
function P.TrocarModo(alvo)
  if postando or ns.Ofertas.Comprando() then return end
  if not ns.Mercado.aberto and alvo ~= "giro" then
    ns.Diga("isso funciona com o leilão aberto.")
    return
  end
  P.Abrir()
  if not f:IsShown() then return end
  Desarmar()
  ns.Mercado.CancelarConsulta()
  if modo == "ofertas" then ns.Ofertas.Pausar() end
  modo = modo == alvo and "vender" or alvo
  if modo ~= "achados" then ns.Achados.Parar() end
  mensagem, oferta, indice, topo = nil, nil, 1, 0
  lista = {}
  if modo == "achados" and not ns.Achados.quando then ns.Achados.Procurar() end
  if modo == "ofertas" then ns.Ofertas.Procurar() end
  P.Recarregar()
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
  if modo == "achados" then return ns.Achados.Procurar() end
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

  local envio = { loc = loc, duracao = a.duracao, qtd = a.qtd, preco = a.preco, commodity = a.commodity, nome = g.info.nome }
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
  if modo == "giro" then
    mensagem = "Esta tela só mostra as vendas."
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
  if not oferta then return end
  if ns.Mercado.Varrendo() then
    mensagem = "Espere o scan terminar."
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
ns.Ouvir("AUCTION_HOUSE_AUCTION_CREATED", function()
  if postando then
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
    if ns.db.opcoes.abrirNoLeilao then
      if f:IsShown() then P.Recarregar() else P.Abrir() end
    end
  elseif oque == "fechou" then
    Desarmar()
    postando, oferta = nil, nil
    modo, lista = "vender", {}
    f:Hide()
  elseif oque == "varredura" then
    oferta = nil
    if f:IsShown() then P.Recarregar() end
  else
    P.Desenhar()
  end
  ns.Controle.Atualizar()
end

f:SetScript("OnHide", function()
  Desarmar()
  ns.Ofertas.Pausar()
  if not ns.Mercado.aberto then modo = "vender" end
  ns.Mercado.CancelarConsulta()
  ns.Controle.Atualizar()
end)
f:SetScript("OnShow", function() ns.Controle.Atualizar() end)

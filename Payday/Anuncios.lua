-- Itens anunciados: o que é seu no leilão, como está perante os outros e se vale retirar.
-- A lista fica salva por personagem, para ver também longe do leilão.
local _, ns = ...
local A = { lista = {} }
ns.Anuncios = A

local MAX_ITENS = 40 -- itens diferentes conferidos ao vivo por vez
A.ROTULO = {
  retirar = { "VALE RETIRAR", 1.00, 0.70, 0.30 }, barato = { "BARATO DEMAIS", 1.00, 0.85, 0.30 },
  caro = { "CARO: ESPERE", 1.00, 0.50, 0.45 }, perto = { "QUASE NO PREÇO", 0.75, 0.90, 0.45 },
  bom = { "NO PREÇO", 0.38, 0.88, 0.38 }, so = { "SÓ VOCÊ", 0.38, 0.88, 0.38 },
  lance = { "COM LANCE", 0.40, 0.70, 1.00 }, vendido = { "VENDIDO", 0.40, 0.70, 1.00 },
  solance = { "SÓ LANCE", 0.80, 0.80, 0.80 }, conferir = { "FALTA CONFERIR", 0.70, 0.70, 0.70 },
  venceu = { "JÁ VENCEU", 0.60, 0.60, 0.60 },
}
local ORDEM = { retirar = 1, barato = 2, caro = 3, perto = 4, bom = 5, so = 6, solance = 7, conferir = 8, lance = 9, vendido = 10, venceu = 11 }

local function Salvos()
  ns.char.anuncios = ns.char.anuncios or { itens = {} }
  return ns.char.anuncios
end

---------------------------------------------------------------- quantas vezes cada item foi anunciado
-- Vários anúncios do mesmo item feitos em seguida são a mesma vez.
local MESMA_VEZ, ESQUECE = 600, 3 * 86400
local function ChaveDe(itemID, link)
  local classe = select(6, C_Item.GetItemInfoInstant(itemID))
  local nome = (classe == 2 or classe == 4) and link and link:match("%[(.-)%]")
  return nome and itemID .. ":" .. nome or itemID
end
local function Contar(id, itemID, link)
  ns.char.vezes = ns.char.vezes or { itens = {}, ids = {} }
  local v, agora = ns.char.vezes, time()
  local novo = not v.ids[id]
  v.ids[id] = agora
  if not novo then return end
  local k = ChaveDe(itemID, link)
  local x = v.itens[k] or { n = 0, ultima = 0 }
  if agora - x.ultima > MESMA_VEZ then x.n = x.n + 1 end
  x.ultima, v.itens[k] = agora, x
end
function A.Vezes(itemID, link)
  local v = ns.char.vezes
  local x = v and v.itens[ChaveDe(itemID, link)]
  return x and x.n or 0
end

---------------------------------------------------------------- avaliação
-- d = { preco (cada), qtd, outros = { { preco, qtd } } do mais barato ao mais caro, vendedor, nivel,
--       deposito (pago; nil = não sei), segundos (até vencer), dia (saída estimada), lance, vendido }
-- Deixar anunciado não custa nada. Retirar perde o depósito e a chance de vender até o vencimento.
function A.Avaliar(d)
  local taxa = 1 - ns.Mercado.TAXA
  if d.vendido then return { codigo = "vendido", texto = "Já vendeu. O dinheiro chega pelo correio." } end
  if d.segundos and d.segundos <= 0 then
    return { codigo = "venceu", texto = "O prazo acabou depois da última leitura. Veja o correio: ou vendeu, ou o item voltou." }
  end
  if d.lance then return { codigo = "lance", texto = "Alguém já deu lance. Deixe terminar." } end
  if not d.preco then return { codigo = "solance", texto = "Está só para lance, sem preço de compra direta. Não comparo." } end
  if not d.outros then return { codigo = "conferir", texto = "Ainda não comparei com os outros anúncios." } end
  if #d.outros == 0 then return { codigo = "so", texto = "Ninguém mais anuncia igual. Mantenha." } end

  local sugerido = ns.Mercado.Sugerir(d.outros, d.dia)
  local frente = 0
  for _, o in ipairs(d.outros) do if o.preco < d.preco then frente = frente + o.qtd end end
  local r = { sugerido = sugerido, frente = frente, menor = d.outros[1].preco }
  local perda, minimo = d.deposito or 0, ns.Veredito.GanhoMinimo(d.nivel)
  local function Fim(codigo, texto) r.codigo, r.texto = codigo, texto return r end

  if frente == 0 then
    local amais = math.floor((sugerido - d.preco) * taxa) * d.qtd - perda
    if #d.outros >= 3 and sugerido >= d.preco * 1.25 and amais >= minimo then
      r.amais = amais
      return Fim("barato", ("Os outros cobram bem mais. Anunciar de novo a %s renderia até %s a mais, mas o seu deve vender logo como está."):format(
        ns.Dinheiro(sugerido), ns.Dinheiro(amais)))
    end
    return Fim("bom", "Você está no menor preço. Mantenha.")
  end
  if sugerido >= d.preco then
    return Fim("bom", ("Há só %d mais baratas, poucas perto do total. Mantenha."):format(frente))
  end
  if d.preco <= sugerido * 1.05 then return Fim("perto", "A diferença é pequena. Mantenha.") end
  if d.segundos and d.segundos < 3600 then return Fim("caro", "Vence em menos de 1 hora. Espere voltar pelo correio.") end
  if d.dia and d.segundos and frente <= d.dia * d.segundos / 86400 * 0.5 then
    return Fim("perto", "As mais baratas costumam sair antes de o seu vencer (estimativa). Mantenha.")
  end
  r.recebe = math.floor(sugerido * taxa) * d.qtd
  if r.recebe - perda < d.vendedor * d.qtd + minimo then
    return Fim("caro", "Baixar o preço quase não rende mais que o vendedor. Deixe até vencer.")
  end
  return Fim("retirar", ("Há mais baratas na sua frente. Vale retirar e anunciar de novo a %s."):format(ns.Dinheiro(sugerido)))
end

-- O jogo não documenta se o preço de um material vem por unidade ou pelo total.
-- Descubro comparando com o meu próprio anúncio, que aparece na busca por unidade.
function A.Unitario(bruto, qtd, meus)
  if not bruto or qtd <= 1 then return bruto end
  for _, p in ipairs(meus) do if p == bruto then return bruto end end
  for _, p in ipairs(meus) do if p * qtd == bruto then return p end end
  return bruto
end

function A.Montar()
  local agora, nivel = time(), UnitLevel("player")
  local lista = {}
  for _, x in ipairs(Salvos().itens) do
    local info = ns.InfoItem(x.link or x.itemID) or ns.InfoItem(x.itemID)
    if info then
      local r = A.Avaliar({ preco = x.preco, qtd = x.qtd, outros = x.outros, vendedor = info.vendedor, nivel = nivel, deposito = x.deposito,
        segundos = x.fim and x.fim - agora, dia = ns.Vendas.PorDia(x.itemID), lance = x.lance, vendido = x.vendido })
      lista[#lista + 1] = { chave = "anuncio:" .. x.id, itemID = x.itemID, info = info, link = x.link or info.link, total = x.qtd, preco = x.preco, x = x, r = r }
    end
  end
  table.sort(lista, function(a, b)
    local oa, ob = ORDEM[a.r.codigo], ORDEM[b.r.codigo]
    if oa ~= ob then return oa < ob end
    local va, vb = (a.preco or 0) * a.total, (b.preco or 0) * b.total
    if va ~= vb then return va > vb end
    return a.x.id < b.x.id
  end)
  return lista
end
function A.Lista() A.lista = A.Montar() return A.lista end

---------------------------------------------------------------- leitura dos meus anúncios
local pedido, busca, retirada
A.lido = false -- já li a lista do servidor nesta visita ao leilão

local function Mudou(texto) ns.Painel.AnunciosMudou(texto) end

local function LerMeus()
  local salvos, antigos, itens = Salvos(), {}, {}
  for _, x in ipairs(salvos.itens) do antigos[x.id] = x end
  local agora = time()
  for i = 1, C_AuctionHouse.GetNumOwnedAuctions() do
    local r = C_AuctionHouse.GetOwnedAuctionInfo(i)
    if r then
      local velho = antigos[r.auctionID] or {}
      Contar(r.auctionID, r.itemKey.itemID, r.itemLink or velho.link)
      local seg = r.timeLeftSeconds
      if not seg and r.timeLeft then seg = select(2, C_AuctionHouse.GetTimeLeftBandInfo(r.timeLeft)) end
      local bruto = r.buyoutAmount and r.buyoutAmount > 0 and r.buyoutAmount or nil
      itens[#itens + 1] = {
        id = r.auctionID, itemID = r.itemKey.itemID, link = r.itemLink or velho.link, qtd = r.quantity, bruto = bruto,
        preco = A.Unitario(bruto, r.quantity, { velho.preco }), fim = seg and agora + seg or velho.fim,
        lance = r.bidder ~= nil and r.bidder ~= "" or nil, vendido = r.status == Enum.AuctionStatus.Sold or nil,
        deposito = velho.deposito, outros = velho.outros, conferido = velho.conferido,
      }
    end
  end
  salvos.itens, salvos.quando = itens, agora
  if ns.char.vezes then
    for id, visto in pairs(ns.char.vezes.ids) do if visto < agora - ESQUECE then ns.char.vezes.ids[id] = nil end end
  end
  A.lido, A.parcial = true, not C_AuctionHouse.HasFullOwnedAuctionResults()
end

local Proximo
local function Conferir()
  if busca then return end
  local fila, vistos = {}, {}
  for _, x in ipairs(Salvos().itens) do
    if not x.vendido and not x.lance and x.preco and not vistos[x.itemID] and #fila < MAX_ITENS then
      vistos[x.itemID] = true
      fila[#fila + 1] = { id = x.itemID }
    end
  end
  if #fila == 0 then return end
  busca = { fila = fila, total = #fila, feitos = 0 }
  Proximo(busca)
end

-- Compara cada anúncio meu deste item com o que os outros cobram agora.
local function Comparar(c)
  local lidos, meus = ns.Ofertas.Ler(c), {}
  for _, a in ipairs(lidos) do if a.meu then meus[#meus + 1] = a.preco end end
  for _, x in ipairs(Salvos().itens) do
    if x.itemID == c.id then
      if c.commodity then x.preco = A.Unitario(x.bruto, x.qtd, meus) end
      local nome = c.info.equipavel and x.link and x.link:match("%[(.-)%]")
      x.outros, x.conferido = {}, time()
      for _, a in ipairs(lidos) do
        -- Na mesma faixa de preço pode haver unidades minhas e de outros.
        local qtd = a.meu and a.qtd - (a.minhas or a.qtd) or a.qtd
        if a.preco and a.preco > 0 and qtd > 0 and (not nome or a.nome == nome) then
          x.outros[#x.outros + 1] = { preco = a.preco, qtd = qtd }
        end
      end
      table.sort(x.outros, function(p, q) return p.preco < q.preco end)
      -- Fica salvo no disco: os mais caros não mudam a avaliação.
      while #x.outros > 60 do table.remove(x.outros) end
    end
  end
end

local function Responder(b, c, veio)
  if busca ~= b or b.atual ~= c then return end
  b.atual = nil
  if veio then Comparar(c) end
  Mudou()
  Proximo(b)
end

function Proximo(b)
  if busca ~= b then return end
  local c = table.remove(b.fila, 1)
  if not c then
    busca = nil
    Mudou()
    return
  end
  b.feitos, b.atual = b.feitos + 1, c
  local function Tentar(vez)
    if busca ~= b or b.atual ~= c then return end
    c.info = c.info or ns.InfoItem(c.id)
    local chave = C_AuctionHouse.MakeItemKey(c.id)
    local k = C_AuctionHouse.GetItemKeyInfo(chave)
    if not c.info or not k then
      if vez >= 6 then return Responder(b, c) end
      C_Timer.After(0.5, function() Tentar(vez + 1) end)
      return
    end
    c.commodity = k.isCommodity
    ns.Mercado.QuandoLivre("anuncios", function()
      if busca ~= b or b.atual ~= c then return end
      c.enviada = true
      ns.Ofertas.Enviar(c)
      -- Se nada mudou desde a última busca, o evento pode não vir.
      C_Timer.After(4, function()
        if busca == b and b.atual == c and C_AuctionHouse.HasSearchResults(chave) then Responder(b, c, true) end
      end)
    end)
    C_Timer.After(12, function() Responder(b, c) end)
  end
  Tentar(1)
end

-- conferir = também comparar com os outros (na tela); sem ele, só guarda a lista.
function A.Atualizar(conferir)
  if not ns.Mercado.aberto or pedido or retirada or ns.Mercado.Varrendo() then return end
  if busca then return end
  local p = { conferir = conferir }
  pedido = p
  ns.Mercado.QuandoLivre("anuncios", function()
    if pedido ~= p then return end
    p.enviado = true
    C_AuctionHouse.QueryOwnedAuctions({})
  end)
  C_Timer.After(10, function()
    if pedido ~= p then return end
    pedido = nil
    if p.conferir then Mudou("O leilão não respondeu. Mostro a última lista que li.") end
  end)
end

ns.Ouvir("OWNED_AUCTIONS_UPDATED", function()
  if not ns.Mercado.aberto or not ns.char then return end
  LerMeus()
  local p = pedido
  if p and p.enviado then
    pedido = nil
    if p.conferir then Conferir() end
  end
  Mudou()
end)
ns.Ouvir("COMMODITY_SEARCH_RESULTS_UPDATED", function(itemID)
  local c = busca and busca.atual
  if c and c.enviada and c.commodity and c.id == itemID then Responder(busca, c, true) end
end)
ns.Ouvir("ITEM_SEARCH_RESULTS_UPDATED", function(itemKey)
  local c = busca and busca.atual
  if c and c.enviada and not c.commodity and itemKey and c.id == itemKey.itemID then Responder(busca, c, true) end
end)

-- O painel acabou de anunciar: guarda já, com o depósito, que o jogo não informa depois.
function A.Anunciei(id, e)
  Contar(id, e.itemID, e.link)
  local salvos = Salvos()
  for _, x in ipairs(salvos.itens) do if x.id == id then x.deposito = e.deposito return end end
  salvos.itens[#salvos.itens + 1] = { id = id, itemID = e.itemID, link = e.link, qtd = e.qtd, bruto = e.preco, preco = e.preco,
    fim = time() + ({ 2, 8, 24 })[e.duracao] * 3600, deposito = e.deposito }
  salvos.quando = salvos.quando or time()
end

---------------------------------------------------------------- retirar
-- retirada = { x, custo, fase = "armada" | "enviada", em }
function A.Retirando() return retirada ~= nil and retirada.fase == "enviada" end
function A.Armada() return retirada ~= nil and retirada.fase == "armada" end
function A.Cancelar() if A.Armada() then retirada = nil end end

local function Fim(texto, saiu)
  local x = retirada and retirada.x
  retirada = nil
  if saiu and x then
    local itens = Salvos().itens
    for i, y in ipairs(itens) do if y == x or y.id == x.id then table.remove(itens, i) break end end
  end
  ns.Log("retirar: " .. texto)
  if not ns.Painel.quadro:IsShown() then ns.Diga(texto) end
  Mudou(texto)
end

function A.Confirmar(g)
  if not g or A.Retirando() then return nil end
  if not ns.Mercado.aberto then return "Para retirar, abra o leilão." end
  if ns.Mercado.Varrendo() then return "Espere o scan terminar." end
  if not A.lido then return "Ainda estou lendo os seus anúncios. Aperte de novo em instantes." end
  local x = g.x
  if retirada and retirada.x.id ~= x.id then retirada = nil end
  if x.vendido then return "Este já vendeu." end
  if not C_AuctionHouse.CanCancelAuction(x.id) then retirada = nil return "O jogo não deixa retirar este anúncio agora." end
  local custo = C_AuctionHouse.GetCancelCost(x.id) or 0
  if custo > GetMoney() then retirada = nil return "Falta dinheiro para retirar: custa " .. ns.Dinheiro(custo) .. "." end
  if not retirada or retirada.custo ~= custo then -- 1º aperto: só mostra o que você perde
    retirada = { x = x, nome = g.info.nome, custo = custo, fase = "armada", em = GetTime() }
    return nil
  end
  if GetTime() - retirada.em < 0.4 then return nil end -- toque duplo sem querer
  if not C_AuctionHouse.IsThrottledMessageSystemReady() then return "O leilão está ocupado. Aperte de novo em instantes." end
  local t = retirada
  t.fase = "enviada"
  busca = nil
  ns.Mercado.SoltarVez("anuncios")
  ns.Log(("retirar: anuncio %d, item %d x%d"):format(x.id, x.itemID, x.qtd))
  C_AuctionHouse.CancelAuction(x.id)
  C_Timer.After(12, function()
    if retirada == t then
      Fim("O leilão não respondeu. Aperte conferir para ver se o anúncio saiu.")
    end
  end)
  return nil
end
ns.Ouvir("AUCTION_CANCELED", function(id)
  if A.Retirando() and (id == retirada.x.id or not id or id == 0) then
    Fim(("Retirado: %dx %s. Volta pelo correio."):format(retirada.x.qtd, retirada.nome), true)
  end
end)
ns.Ouvir("AUCTION_HOUSE_SHOW_ERROR", function(erro)
  if not A.Retirando() then return end
  local texto = AuctionHouseUtil and AuctionHouseUtil.GetErrorText and AuctionHouseUtil.GetErrorText(erro)
  Fim("O leilão recusou: " .. (texto or ("erro " .. tostring(erro))))
end)

---------------------------------------------------------------- abrir, pausar e fechar
function A.Pausar()
  A.Cancelar()
  busca = nil
  if pedido then pedido.conferir = nil else ns.Mercado.SoltarVez("anuncios") end
end
function A.Parar()
  A.Cancelar()
  busca, pedido = nil, nil
  ns.Mercado.SoltarVez("anuncios")
end
function A.Fechou()
  A.Parar()
  retirada, A.lido = nil, false
end
-- Entrar na tela, no leilão, lê e compara tudo de novo.
function A.Entrar()
  if pedido then pedido.conferir = true return end
  A.Atualizar(true)
end

---------------------------------------------------------------- tela
local function Tempo(seg)
  if seg < 3600 then return ("%d min"):format(math.max(1, math.floor(seg / 60))) end
  return ("%d h"):format(math.floor(seg / 3600 + 0.5))
end

function A.Situacao()
  if ns.Mercado.Varrendo() then return ("escaneando... %d itens"):format(ns.Mercado.Varrendo().itens) end
  if busca then return ("conferindo %d de %d"):format(busca.feitos, busca.total) end
  if pedido then return "lendo os seus anúncios..." end
  local quando = Salvos().quando
  return quando and "lista lida " .. ns.Idade(quando) or ""
end
function A.Vazio()
  if pedido or busca then return "Lendo os seus anúncios..." end
  if not Salvos().quando then return "Ainda não li os seus anúncios. Abra o leilão uma vez e eu guardo a lista." end
  return "Você não tem nada anunciado."
end

-- Preço típico: metade do que os outros têm à venda custa até isto. O menor preço sozinho engana.
function A.Tipico(outros)
  local total, soma = 0, 0
  for _, o in ipairs(outros) do total = total + o.qtd end
  for _, o in ipairs(outros) do
    soma = soma + o.qtd
    if soma * 2 >= total then return o.preco end
  end
end

function A.Cartao(g)
  local x, r = g.x, g.r
  local a = A.ROTULO[r.codigo]
  local c = { nome = ("%s x%d"):format(g.link, x.qtd), selo = a[1], cor = { a[2], a[3], a[4] }, frase = r.texto, quadros = {} }
  local t, taxa = c.quadros, 1 - ns.Mercado.TAXA
  local verde, vermelho = { 0.45, 0.90, 0.45 }, { 1, 0.60, 0.50 }
  if x.preco then
    t[#t + 1] = { "Seu preço, cada", ns.Dinheiro(x.preco) }
    if r.menor then
      t[#t + 1] = { "Menor dos outros", ns.Dinheiro(r.menor), r.menor < x.preco and vermelho or verde }
      t[#t + 1] = { "Preço típico agora", ns.Dinheiro(A.Tipico(x.outros)) }
      t[#t + 1] = { "Mais baratas que a sua", r.frente }
    end
    t[#t + 1] = { "Se vender como está", ns.Dinheiro(x.preco * x.qtd * taxa) }
    if r.codigo == "retirar" or r.codigo == "barato" then
      t[#t + 1] = { "Anunciando a " .. ns.Dinheiro(r.sugerido), ns.Dinheiro(math.floor(r.sugerido * taxa) * x.qtd), verde }
      t[#t + 1] = { "Depósito que perde", x.deposito and ns.Dinheiro(x.deposito) or "não sei", vermelho }
    end
  end
  if x.fim and x.fim > time() and not x.vendido then t[#t + 1] = { "Vence em cerca de", Tempo(x.fim - time()) } end
  local n = {}
  if r.codigo == "retirar" or r.codigo == "barato" then n[1] = "Anunciar de novo cobra outro depósito." end
  if x.conferido then n[#n + 1] = "Preços conferidos " .. ns.Idade(x.conferido) .. "." end
  if A.parcial then n[#n + 1] = "O jogo ainda não mandou todos os seus anúncios." end
  c.nota = table.concat(n, " ")
  local compra = ns.Compras.Frase(x.itemID, x.preco)
  if compra then c.frase = c.frase .. "\n" .. compra end
  local vezes = A.Vezes(x.itemID, x.link)
  if vezes > 0 then c.frase = c.frase .. "\n" .. vezes .. "ª vez anunciado." end
  return c
end

function A.Aviso()
  if not retirada then return nil end
  if retirada.fase == "enviada" then return "Retirando o anúncio..." end
  local x = retirada.x
  return ("|cffffa040Confirmar: retirar %dx %s?|r Você perde o depósito%s%s.%s Aperte de novo."):format(x.qtd, retirada.nome,
    x.deposito and " de " .. ns.Dinheiro(x.deposito) or "", retirada.custo > 0 and " e paga mais " .. ns.Dinheiro(retirada.custo) or "",
    x.lance and " Já tem lance!" or "")
end

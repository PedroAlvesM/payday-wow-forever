-- Oportunidades de compra (no código, "ofertas"): barato para revender ou para usar na profissão,
-- dentro do dinheiro que o personagem tem agora. Compra direta ou lance.
-- 1) o scan aponta suspeitos; 2) cada um é conferido ao vivo; 3) a compra é conferida de novo e
-- só acontece no segundo aperto do jogador. Nada aqui compra sozinho.
local _, ns = ...
local O = { lista = {} }
ns.Ofertas = O

local MAX_BARATOS, MAX_LANCES, MOSTRAR = 30, 10, 30
local ESPERA_HISTORICO = 3 * 3600 -- scans seguidos contam como um só

---------------------------------------------------------------- histórico de preços
-- d.hist[id] = até 5 menores preços, de scans com pelo menos 3 h entre eles.
local function Mediana(h)
  if not h or #h == 0 then return nil, 0 end
  local t = {}
  for i, v in ipairs(h) do t[i] = v end
  table.sort(t)
  return t[math.floor((#t + 1) / 2)], #t
end
O.Mediana = Mediana

local function Guardar(d, preco)
  if d.histQuando and time() - d.histQuando < ESPERA_HISTORICO then return end
  d.histQuando = time()
  for id, p in pairs(preco) do
    local h = d.hist[id] or {}
    h[#h + 1] = p
    if #h > 5 then table.remove(h, 1) end
    d.hist[id] = h
  end
end

---------------------------------------------------------------- avaliação (funções puras)
-- Por quanto dá para revender, olhando os outros anúncios (do mais barato ao mais caro) e o histórico.
-- Devolve preço e confiança: "boa" ou "fraca". nil = sem base para dizer.
function O.Revenda(outros, hist)
  local h, n = Mediana(hist)
  local proximo = outros[1] and math.max(1, outros[1].preco - 1)
  if h and proximo and (n >= 2 or #outros >= 2) then
    return math.min(h, proximo), n >= 3 and #outros >= 3 and "boa" or "fraca", n
  elseif h and n >= 3 then return h, "fraca", n
  elseif proximo and #outros >= 3 then return proximo, "fraca", n end
end

-- Quanto custa levar as primeiras q unidades.
function O.Custo(niveis, q)
  local custo = 0
  for _, l in ipairs(niveis) do
    local n = math.min(q, l.qtd)
    custo, q = custo + n * l.preco, q - n
    if q <= 0 then break end
  end
  return custo
end

local function Liquido(revenda) return math.floor(revenda * (1 - ns.Mercado.TAXA)) end

-- c = { vendedor, hist, nivel, teto (o dinheiro de agora),
--       uso (nome da profissão que usa o material), falta (quantos ainda guardar) }
local function Aceita(c, custo, qtd, revenda)
  local ganho = Liquido(revenda) * qtd - custo
  if ganho < ns.Veredito.GanhoMinimo(c.nivel) or ganho < custo * 0.25 then return nil end
  return ganho
end
local function Certo(c, custo, qtd)
  local ganho = c.vendedor * qtd - custo
  return ganho >= ns.Veredito.GanhoMinimo(c.nivel) and ganho or nil
end

-- Mercadoria empilhável: o jogo vende sempre a partir da unidade mais barata.
function O.AvaliarMercadoria(anuncios, c)
  local compraveis, outrosMeus = {}, {}
  for _, a in ipairs(anuncios) do
    if a.meu then outrosMeus[#outrosMeus + 1] = a else compraveis[#compraveis + 1] = a end
  end
  local certo
  do -- abaixo do que o vendedor paga: não depende de revender
    local qtd, custo, niveis = 0, 0, {}
    for _, a in ipairs(compraveis) do
      if a.preco >= c.vendedor then break end
      local n = math.min(a.qtd, math.floor((c.teto - custo) / a.preco))
      if n < 1 then break end
      niveis[#niveis + 1] = { preco = a.preco, qtd = n }
      qtd, custo = qtd + n, custo + n * a.preco
      if n < a.qtd then break end
    end
    local ganho = qtd > 0 and Certo(c, custo, qtd)
    if ganho then certo = { tipo = "comprar", confianca = "certo", qtd = qtd, max = qtd, custo = custo, ganho = ganho, niveis = niveis, unidade = c.vendedor } end
  end
  local melhor
  local qtd, custo, niveis = 0, 0, {}
  local h, vistos = Mediana(c.hist)
  -- Pilha que não cabe no bolso: dá para levar uma parte, se já conheço o preço normal.
  -- O que sobra barato concorre na revenda, então conta como aposta. Se a sobra é maior que o
  -- resto do mercado, o preço caiu de verdade e não é oportunidade.
  local function Parte(i, a)
    if not h or vistos < 2 then return end
    local n = math.min(a.qtd, math.floor((c.teto - custo) / a.preco))
    if n < 1 then return end
    local resto, revenda = 0, h
    for j = i + 1, #compraveis do resto = resto + compraveis[j].qtd end
    if compraveis[i + 1] then revenda = math.min(h, compraveis[i + 1].preco - 1) end
    if outrosMeus[1] then revenda = math.min(revenda, outrosMeus[1].preco) end
    if a.qtd - n > resto or a.preco * 1.25 > Liquido(revenda) then return end
    local total = custo + n * a.preco
    local ganho = Aceita(c, total, qtd + n, revenda)
    if ganho and (not melhor or ganho > melhor.ganho) then
      local copia = {}
      for j = 1, i - 1 do copia[j] = niveis[j] end
      copia[i] = { preco = a.preco, qtd = n }
      melhor = { tipo = "comprar", confianca = "fraca", qtd = qtd + n, max = qtd + n, custo = total, ganho = ganho, niveis = copia,
        unidade = Liquido(revenda), revenda = revenda, scans = vistos, outros = #compraveis - i + #outrosMeus, sobra = a.qtd - n }
    end
  end
  for i, a in ipairs(compraveis) do
    -- Levando a faixa inteira, não sobra ninguém vendendo no preço barato.
    if custo + a.qtd * a.preco > c.teto then
      Parte(i, a)
      break
    end
    qtd, custo = qtd + a.qtd, custo + a.qtd * a.preco
    niveis[i] = { preco = a.preco, qtd = a.qtd }
    local outros = {}
    for _, m in ipairs(outrosMeus) do outros[#outros + 1] = m end
    for j = i + 1, #compraveis do outros[#outros + 1] = compraveis[j] end
    table.sort(outros, function(x, y) return x.preco < y.preco end)
    local revenda, confianca, scans = O.Revenda(outros, c.hist)
    if revenda and a.preco * 1.25 <= Liquido(revenda) then
      local ganho = Aceita(c, custo, qtd, revenda)
      if ganho and (not melhor or ganho > melhor.ganho) then
        local copia = {}
        for j, l in ipairs(niveis) do copia[j] = l end
        melhor = { tipo = "comprar", confianca = confianca, qtd = qtd, max = qtd, custo = custo, ganho = ganho, niveis = copia,
          unidade = Liquido(revenda), revenda = revenda, scans = scans, outros = #outros }
      end
    end
  end
  -- O ganho certo vale mais que uma aposta só um pouco maior.
  if certo and (not melhor or certo.ganho * 2 >= melhor.ganho) then melhor = certo end
  -- Material da profissão mais barato que o normal: vale para usar, mesmo sem revenda.
  if not melhor and c.uso and h and vistos >= 2 then
    qtd, custo, niveis = 0, 0, {}
    for _, a in ipairs(compraveis) do
      if a.preco > h * 0.8 then break end
      local n = math.min(a.qtd, c.falta - qtd, math.floor((c.teto - custo) / a.preco))
      if n < 1 then break end
      niveis[#niveis + 1] = { preco = a.preco, qtd = n }
      qtd, custo = qtd + n, custo + n * a.preco
    end
    local economia = h * qtd - custo
    if qtd > 0 and economia >= ns.Veredito.GanhoMinimo(c.nivel) then
      melhor = { tipo = "comprar", confianca = "usar", qtd = qtd, max = qtd, custo = custo, ganho = economia, niveis = niveis, unidade = h, scans = vistos }
    end
  end
  if melhor then melhor.uso = c.uso end
  return melhor and { melhor } or {}
end

-- Item avulso: cada anúncio é um leilão, com compra direta, lance ou os dois.
function O.AvaliarItem(anuncios, c)
  local compra, lance
  local function Julgar(a, custo, tipo)
    if custo > c.teto then return nil end
    local outros, iguais = {}, 0
    for _, b in ipairs(anuncios) do
      if b ~= a and b.preco and b.preco > 0 and (not c.equipavel or b.nome == a.nome) then
        if b.preco > custo * 1.05 then outros[#outros + 1] = b elseif not b.meu then iguais = iguais + 1 end
      end
    end
    table.sort(outros, function(x, y) return x.preco < y.preco end)
    local o
    local ganho = Certo(c, custo, 1)
    if ganho then o = { confianca = "certo", ganho = ganho, unidade = c.vendedor } end
    -- O bônus do equipamento muda o preço: ali o histórico por item não serve.
    local revenda, confianca, scans = O.Revenda(outros, not c.equipavel and c.hist or nil)
    ganho = revenda and Aceita(c, custo, 1, revenda)
    if ganho and (not o or ganho > o.ganho * 2) then
      o = { confianca = confianca, ganho = ganho, unidade = Liquido(revenda), revenda = revenda, scans = scans, outros = #outros }
    end
    if not o then return nil end
    o.tipo, o.custo, o.qtd, o.max, o.leilao, o.link, o.iguais = tipo, custo, 1, 1, a.id, a.link, iguais
    o.tempo, o.segundos = a.tempo, a.segundos
    return o
  end
  for _, a in ipairs(anuncios) do
    if not a.meu then
      local x = a.preco and a.preco > 0 and Julgar(a, a.preco, "comprar")
      if x and (not compra or x.ganho > compra.ganho) then compra = x end
      if a.lance and a.lance > 0 and not a.lanceMeu and (not a.preco or a.preco <= 0 or a.lance < a.preco) then
        local y = Julgar(a, a.lance, "lance")
        if y and (not lance or y.ganho > lance.ganho) then lance = y end
      end
    end
  end
  local r = {}
  if compra then r[#r + 1] = compra end
  -- O lance só interessa se render bem mais que comprar na hora.
  if lance and (not compra or lance.ganho >= compra.ganho * 1.2) then r[#r + 1] = lance end
  return r
end

-- Quanto sugiro gastar em cada compra, em parte do dinheiro de agora. É só sugestão: a quantidade
-- já vem preenchida com ela, e LB/RB vão até o.max.
local PARTE = { certo = 0.5, boa = 0.25, usar = 0.25, fraca = 0.1 }
local function Levar(o, q)
  o.qtd = q
  if o.niveis then
    o.custo = O.Custo(o.niveis, q)
    o.ganho = o.unidade * q - o.custo
  end
end
function O.Sugerir(o, dinheiro)
  o.gastar = math.floor(dinheiro * PARTE[o.confianca])
  local q = o.max
  if o.niveis then
    while q > 0 and O.Custo(o.niveis, q) > o.gastar do q = q - 1 end
  elseif o.custo > o.gastar then q = 0 end
  o.sugerido = q -- 0: nem uma unidade cabe na sugestão
  if not o.escolhida then Levar(o, math.max(1, q)) end
end

---------------------------------------------------------------- suspeitos do scan
local preparo, fila, busca, pausada

-- O preço do vendedor só vem depois que o jogo carrega o item. Guardo, porque não muda.
local function Vendedor(id)
  local v = ns.db.vendedor[id]
  if v then return v end
  local info = ns.InfoItem(id)
  if info then ns.db.vendedor[id] = info.vendedor return info.vendedor end
end

-- Profissão que usa o material agora e quantos faltam para a reserva.
local function UsoDe(id, info)
  if not info or info.equipavel then return nil end
  local u = ns.Profissoes.Uso(id, info)
  if not u or (u.estado ~= "agora" and u.estado ~= "talvez") then return nil end
  local falta = ns.db.opcoes.reserva - (C_Item.GetItemCount(id) or 0)
  if falta > 0 then return u.nome, falta end
end

function O.Suspeitos() return fila and #fila or nil end

local function Escolher(p)
  local dinheiro, nivel = GetMoney(), UnitLevel("player")
  local teto = dinheiro
  local baratos, lances = {}, {}
  for _, id in ipairs(p.ids) do
    local preco, qtd = p.preco[id], p.qtd[id]
    local vendedor = ns.db.vendedor[id] or 0
    local _, _, _, _, _, classe = C_Item.GetItemInfoInstant(id)
    local equipavel = classe == 2 or classe == 4
    local h, n = Mediana(p.hist[id])
    local valor = vendedor
    if h and not equipavel and not p.versoes[id] and preco <= h * 0.65 then valor = math.max(valor, Liquido(h)) end
    local uso, falta
    if h and n >= 2 and not equipavel and preco <= h * 0.8 then uso, falta = UsoDe(id, ns.InfoItem(id)) end
    if uso and preco <= teto and valor <= preco then
      baratos[#baratos + 1] = { id = id, nota = (h - preco) * math.min(qtd, falta, math.floor(teto / preco)), hist = p.hist[id] }
    elseif preco <= teto and valor > preco then
      local cabem = math.min(qtd, math.floor(teto / preco))
      baratos[#baratos + 1] = { id = id, nota = (valor - preco) * cabem, hist = p.hist[id] }
    elseif equipavel and vendedor >= ns.Veredito.GanhoMinimo(nivel) and vendedor <= dinheiro then
      -- O scan não mostra lances. Onde a compra direta já é quase o preço do vendedor, é mais provável haver lance abaixo.
      lances[#lances + 1] = { id = id, nota = vendedor / preco, hist = p.hist[id] }
    end
  end
  local function Ordem(a, b) if a.nota ~= b.nota then return a.nota > b.nota end return a.id < b.id end
  table.sort(baratos, Ordem)
  table.sort(lances, Ordem)
  local r = {}
  for i = 1, math.min(#baratos, MAX_BARATOS) do r[#r + 1] = baratos[i] end
  O.baratos = #r
  for i = 1, math.min(#lances, MAX_LANCES) do r[#r + 1] = lances[i] end
  return r
end

-- Em lotes: o leilão pode ter milhares de itens, e o jogo não pode engasgar.
local function Carregar(p)
  if preparo ~= p then return end
  local ate = math.min(p.i + 100, #p.ids)
  for i = p.i + 1, ate do
    if not Vendedor(p.ids[i]) then p.falta[#p.falta + 1] = p.ids[i] end
  end
  p.i = ate
  if p.i < #p.ids then
    C_Timer.After(0.1, function() Carregar(p) end)
    return
  end
  if #p.falta > 0 and p.voltas < 4 then
    p.voltas = p.voltas + 1
    C_Timer.After(1.5, function()
      if preparo ~= p then return end
      local falta = {}
      for _, id in ipairs(p.falta) do if not Vendedor(id) then falta[#falta + 1] = id end end
      p.falta = falta
      Carregar(p)
    end)
    return
  end
  preparo = nil
  fila = Escolher(p)
  ns.Log(("ofertas: %d suspeitos, %d sem dados"):format(#fila, #p.falta))
  if ns.Painel.Modo() == "ofertas" then O.Conferir()
  elseif O.baratos > 0 and ns.Mercado.aberto then
    ns.Diga(("%d itens parecem baratos demais. Para conferir: RT no painel ou /payday oportunidades."):format(O.baratos))
  end
  ns.Painel.OfertasMudou()
end

-- Chamado no fim de cada scan completo, antes de os preços novos entrarem no histórico.
function O.AoEscanear(d, v)
  if not d.hist then
    d.hist = {}
    if d.quando then Guardar(d, d.preco) d.histQuando = nil end
  end
  local p = { ids = {}, preco = v.preco, qtd = v.qtd, versoes = v.versoes, hist = {}, falta = {}, i = 0, voltas = 0 }
  for id in pairs(v.preco) do
    p.ids[#p.ids + 1] = id
    if d.hist[id] then p.hist[id] = { unpack(d.hist[id]) } end
  end
  table.sort(p.ids)
  Guardar(d, v.preco)
  fila, preparo, O.lista, O.mensagem = nil, p, {}, nil
  Carregar(p)
end

---------------------------------------------------------------- conferência ao vivo
local function Chave(c) return C_AuctionHouse.MakeItemKey(c.id) end

local function Enviar(c, porLance)
  local s = Enum.AuctionHouseSortOrder
  local ordem = c.commodity and {} or { { sortOrder = porLance and s.Bid or s.Buyout, reverseSort = false } }
  if c.info.equipavel then C_AuctionHouse.SendSellSearchQuery(Chave(c), ordem, false)
  else C_AuctionHouse.SendSearchQuery(Chave(c), ordem, false) end
end

local function Ler(c)
  local t = {}
  if c.commodity then
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(c.id) do
      local r = C_AuctionHouse.GetCommoditySearchResultInfo(c.id, i)
      if r then t[#t + 1] = { preco = r.unitPrice, qtd = r.quantity, meu = r.containsOwnerItem or r.containsAccountItem } end
    end
    table.sort(t, function(a, b) return a.preco < b.preco end)
  else
    local chave, eu = Chave(c), UnitGUID("player")
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(chave) do
      local r = C_AuctionHouse.GetItemSearchResultInfo(chave, i)
      if r then
        t[#t + 1] = { id = r.auctionID, preco = r.buyoutAmount, lance = r.minBid, qtd = 1, link = r.itemLink,
          nome = r.itemLink and r.itemLink:match("%[(.-)%]"), meu = r.containsOwnerItem or r.containsAccountItem,
          lanceMeu = r.bidder ~= nil and r.bidder == eu, tempo = r.timeLeft, segundos = r.timeLeftSeconds }
      end
    end
  end
  return t
end

local function Ordenar()
  local peso = { certo = 1, boa = 2, usar = 3, fraca = 4 }
  local nivel = UnitLevel("player")
  for _, o in ipairs(O.lista) do o.nota = ns.Achados.Nota(o.ganho, o.custo, nivel) end
  table.sort(O.lista, function(a, b)
    if a.confianca ~= b.confianca then return peso[a.confianca] < peso[b.confianca] end
    if a.nota ~= b.nota then return a.nota > b.nota end -- ganho em relação ao gasto
    return a.chave < b.chave
  end)
  while #O.lista > MOSTRAR do table.remove(O.lista) end
end

local Proximo
local function Responder(b, c)
  if busca ~= b or b.atual ~= c then return end
  b.atual = nil
  if c.enviada then
    local anuncios = Ler(c)
    local uso, falta = UsoDe(c.id, c.info)
    local ctx = { uso = uso, falta = falta, vendedor = c.info.vendedor, hist = c.hist, nivel = UnitLevel("player"),
      teto = GetMoney(), equipavel = c.info.equipavel }
    local achadas = c.commodity and O.AvaliarMercadoria(anuncios, ctx) or O.AvaliarItem(anuncios, ctx)
    for _, o in ipairs(achadas) do
      o.itemID, o.info, o.vendedor, o.commodity, o.total = c.id, c.info, c.info.vendedor, c.commodity, 1
      o.link = o.link or c.info.link
      o.chave = "oferta:" .. c.id .. ":" .. o.tipo
      O.Sugerir(o, GetMoney())
      O.lista[#O.lista + 1] = o
    end
    if #achadas > 0 then Ordenar() end
  end
  ns.Painel.OfertasMudou()
  Proximo(b)
end

function Proximo(b)
  if busca ~= b then return end
  local c = table.remove(b.fila, 1)
  if not c then
    busca = nil
    if #O.lista == 0 then O.mensagem = "Nenhuma oportunidade agora para o seu dinheiro. Quanto mais scans em horários diferentes, melhor eu conheço os preços." end
    ns.Log("ofertas: " .. #O.lista)
    ns.Painel.OfertasMudou()
    return
  end
  b.feitos, b.atual = b.feitos + 1, c
  local function Tentar(vez)
    if busca ~= b or b.atual ~= c then return end
    c.info = c.info or ns.InfoItem(c.id)
    local k = C_AuctionHouse.GetItemKeyInfo(Chave(c))
    if not c.info or not k then
      if vez >= 6 then return Responder(b, c) end
      C_Timer.After(0.5, function() Tentar(vez + 1) end)
      return
    end
    c.commodity = k.isCommodity
    ns.Mercado.QuandoLivre("ofertas", function()
      if busca ~= b or b.atual ~= c then return end
      c.enviada = true
      Enviar(c)
    end)
    C_Timer.After(8, function() Responder(b, c) end)
  end
  Tentar(1)
end

function O.Conferir()
  if busca or not fila or not ns.Mercado.aberto then return end
  local b = { fila = fila, feitos = 0, total = #fila }
  busca, fila, O.lista, O.mensagem, O.quando = b, nil, {}, nil, time()
  Proximo(b)
end

-- Chamado ao entrar na tela e pelo botão de escanear.
function O.Procurar(forcar)
  if O.Comprando() or busca or preparo or ns.Mercado.Varrendo() then return end
  if fila then return O.Conferir() end
  if pausada and not forcar then
    busca, pausada = pausada, nil
    return Proximo(busca)
  end
  if forcar or not O.quando then ns.Mercado.Escanear() end
end

function O.Situacao()
  local v = ns.Mercado.Varrendo()
  if v then return ("escaneando... %d itens"):format(v.itens) end
  if preparo then return "comparando os preços..." end
  if busca then return ("conferindo %d de %d"):format(busca.feitos, busca.total) end
  return O.quando and ("conferi " .. ns.Idade(O.quando)) or ""
end
function O.Ocupado() return busca ~= nil or preparo ~= nil or ns.Mercado.Varrendo() ~= nil end

---------------------------------------------------------------- compra
-- compra = { o, qtd, custo, fase = "conferindo" | "pronta" | "enviada", em }
local compra
function O.Comprando() return compra and compra.fase == "enviada" end
function O.Armada() return compra ~= nil and compra.fase ~= "enviada" end

function O.Cancelar()
  if not compra or compra.fase == "enviada" then return end
  if compra.o.commodity then C_AuctionHouse.CancelCommoditiesPurchase() end
  compra = nil
  ns.Mercado.SoltarVez("compra")
end

local function Tirar(o)
  for i, x in ipairs(O.lista) do
    if x == o then table.remove(O.lista, i) return end
  end
end
local function Fim(texto, tirar)
  local o = compra and compra.o
  compra = nil
  ns.Mercado.SoltarVez("compra")
  if tirar and o then Tirar(o) end
  ns.Log("compra: " .. texto)
  if not ns.Painel.quadro:IsShown() then ns.Diga(texto) end
  ns.Painel.OfertasMudou(texto)
end

-- O dinheiro mudou: o que não cabe mais no bolso diminui ou sai da lista.
ns.Ouvir("PLAYER_MONEY", function()
  if #O.lista == 0 then return end
  local fica, limite, minimo = {}, GetMoney(), ns.Veredito.GanhoMinimo(UnitLevel("player"))
  for _, o in ipairs(O.lista) do
    if compra and compra.o == o then
      fica[#fica + 1] = o
    elseif o.niveis then
      local q = o.max
      while q > 0 and O.Custo(o.niveis, q) > limite do q = q - 1 end
      if q > 0 and o.unidade * q - O.Custo(o.niveis, q) >= minimo then
        o.sobra = o.sobra and o.sobra + o.max - q
        o.max = q
        if o.qtd > q then Levar(o, q) end
        O.Sugerir(o, limite)
        fica[#fica + 1] = o
      end
    elseif o.custo <= limite then
      O.Sugerir(o, limite)
      fica[#fica + 1] = o
    end
  end
  O.lista = fica
  ns.Painel.OfertasMudou()
end)

local SUMIU = "Já foi vendido ou o preço mudou. Tirei da lista."

local function Reconferir()
  local x = compra
  if not x or x.fase ~= "conferindo" or not x.pedida or x.o.commodity then return end
  for _, a in ipairs(Ler(x.busca)) do
    local valor = x.o.tipo == "lance" and a.lance or a.preco
    if a.id == x.o.leilao and valor == x.custo and not a.lanceMeu then
      x.fase, x.em = "pronta", GetTime()
      ns.Painel.OfertasMudou()
      return
    end
  end
  Fim(SUMIU, true)
end

function O.Confirmar(o)
  if not o or O.Comprando() then return nil end
  if ns.Mercado.Varrendo() then return "Espere o scan terminar." end
  if compra and compra.o ~= o then O.Cancelar() end
  if not C_AuctionHouse.IsThrottledMessageSystemReady() and not (compra and compra.fase == "conferindo") then
    return "O leilão está ocupado. Aperte de novo em instantes."
  end
  local x = compra
  if not x then -- 1º aperto: confere o preço de novo, sem gastar nada
    if o.custo > GetMoney() then return "Falta dinheiro para esta compra." end
    x = { o = o, qtd = o.qtd, custo = o.custo, fase = "conferindo", busca = { id = o.itemID, info = o.info, commodity = o.commodity } }
    compra = x
    if o.commodity then
      -- O servidor responde com o preço garantido por alguns segundos.
      C_AuctionHouse.StartCommoditiesPurchase(o.itemID, o.qtd, math.ceil(o.custo / o.qtd))
    else
      ns.Mercado.QuandoLivre("compra", function()
        if compra ~= x then return end
        x.pedida = true
        Enviar(x.busca, o.tipo == "lance")
      end)
    end
    C_Timer.After(10, function()
      if compra == x and x.fase == "conferindo" then
        O.Cancelar()
        ns.Painel.OfertasMudou("O leilão não respondeu. Nada foi comprado.")
      end
    end)
    return nil
  end
  if x.fase == "conferindo" then return "Conferindo o preço. Aperte de novo em instantes." end
  if GetTime() - x.em < 0.4 then return nil end -- toque duplo sem querer
  if x.custo > GetMoney() then O.Cancelar() return "Falta dinheiro para esta compra." end
  if o.commodity and C_AuctionHouse.GetQuoteDurationRemaining() <= 0 then
    O.Cancelar()
    return "O preço garantido venceu. Aperte de novo para conferir."
  end
  x.fase = "enviada"
  ns.Log(("%s: item %d x%d por %d"):format(o.tipo, o.itemID, x.qtd, x.custo))
  if o.commodity then C_AuctionHouse.ConfirmCommoditiesPurchase(o.itemID, x.qtd)
  else C_AuctionHouse.PlaceBid(o.leilao, x.custo) end
  C_Timer.After(12, function()
    if compra == x then
      Fim("O leilão não respondeu. Veja o seu dinheiro, o correio e a aba de lances antes de repetir.", true)
    end
  end)
  return nil
end

function O.Quantidade(o, sinal)
  if not o or O.Comprando() then return end
  if o.max <= 1 then return "Este item sai um por vez." end
  O.Cancelar()
  local passo = o.max > 20 and 5 or 1
  local q = math.max(1, math.min(o.max, o.qtd + sinal * passo))
  -- Para na sugestão ao passar por ela; o próximo aperto segue.
  if (o.qtd - o.sugerido) * (q - o.sugerido) < 0 and o.sugerido > 0 then q = o.sugerido end
  o.escolhida = true
  Levar(o, q)
end

function O.Parar()
  O.Cancelar()
  busca, preparo, pausada = nil, nil, nil
  ns.Mercado.SoltarVez("ofertas")
end
function O.Fechou()
  O.Parar()
  compra, fila, O.quando, O.lista = nil, nil, nil, {}
end
-- Sair da tela pausa a conferência; voltar continua de onde parou.
function O.Pausar()
  O.Cancelar()
  if busca then
    local c = busca.atual
    if c then
      table.insert(busca.fila, 1, { id = c.id, hist = c.hist })
      busca.atual, busca.feitos = nil, busca.feitos - 1
    end
    pausada, busca = busca, nil
    ns.Mercado.SoltarVez("ofertas")
  end
end

---------------------------------------------------------------- respostas do jogo
ns.Ouvir("COMMODITY_SEARCH_RESULTS_UPDATED", function(itemID)
  local c = busca and busca.atual
  if c and c.enviada and c.commodity and c.id == itemID then Responder(busca, c) end
end)
ns.Ouvir("ITEM_SEARCH_RESULTS_UPDATED", function(itemKey)
  if not itemKey then return end
  if compra and compra.o.itemID == itemKey.itemID then Reconferir() end
  local c = busca and busca.atual
  if c and c.enviada and not c.commodity and c.id == itemKey.itemID then Responder(busca, c) end
end)
ns.Ouvir("COMMODITY_PRICE_UPDATED", function(_, total)
  local x = compra
  if not x or not x.o.commodity or x.fase ~= "conferindo" then return end
  if total > x.custo then
    C_AuctionHouse.CancelCommoditiesPurchase()
    Fim(SUMIU, true)
    return
  end
  x.custo, x.fase, x.em = total, "pronta", GetTime()
  ns.Painel.OfertasMudou()
end)
ns.Ouvir("COMMODITY_PRICE_UNAVAILABLE", function()
  if compra and compra.o.commodity and compra.fase ~= "enviada" then Fim(SUMIU, true) end
end)
local function Comprado()
  local x = compra
  Fim(("Comprado: %dx %s por %s. Chega pelo correio."):format(x.qtd, x.o.info.nome, ns.Dinheiro(x.custo)), true)
end
ns.Ouvir("COMMODITY_PURCHASE_SUCCEEDED", function() if O.Comprando() and compra.o.commodity then Comprado() end end)
ns.Ouvir("COMMODITY_PURCHASE_FAILED", function()
  if O.Comprando() and compra.o.commodity then Fim("A compra falhou. Nada foi gasto.", true) end
end)
ns.Ouvir("AUCTION_HOUSE_PURCHASE_COMPLETED", function(leilao)
  if O.Comprando() and not compra.o.commodity and compra.o.leilao == leilao then Comprado() end
end)
local function LanceDado()
  if not O.Comprando() or compra.o.tipo ~= "lance" then return end
  Fim(("Lance dado: %s por %s. Se cobrirem, o dinheiro volta pelo correio."):format(compra.o.info.nome, ns.Dinheiro(compra.custo)), true)
end
ns.Ouvir("BID_ADDED", LanceDado)
ns.Ouvir("AUCTION_HOUSE_SHOW_NOTIFICATION", function(n)
  if n == Enum.AuctionHouseNotification.BidPlaced then LanceDado() end
end)
ns.Ouvir("AUCTION_HOUSE_SHOW_ERROR", function(erro)
  if not compra then return end
  local texto = AuctionHouseUtil and AuctionHouseUtil.GetErrorText and AuctionHouseUtil.GetErrorText(erro)
  Fim("O leilão recusou: " .. (texto or ("erro " .. tostring(erro))), false)
end)

---------------------------------------------------------------- textos
O.COR = { certo = { 0.35, 0.85, 0.35 }, boa = { 0.60, 0.80, 0.30 }, usar = { 0.40, 0.70, 1.00 }, fraca = { 1.00, 0.70, 0.30 } }

local function Tempo(o)
  local s = o.segundos
  if not s and o.tempo then _, s = C_AuctionHouse.GetTimeLeftBandInfo(o.tempo) end
  if not s then return "" end
  if s < 3600 then return (" Termina em até %d min."):format(math.max(1, math.ceil(s / 60))) end
  return (" Termina em até %d h."):format(math.ceil(s / 3600))
end

function O.Rotulo(o) return (o.tipo == "lance" and "LANCE +" or o.confianca == "usar" and "USAR +" or "+") .. ns.Dinheiro(o.ganho) end

function O.Detalhe(o)
  local t = { o.link }
  if o.tipo == "lance" then
    t[2] = ("Lance: %s.%s Só ganha se ninguém cobrir."):format(ns.Dinheiro(o.custo), Tempo(o))
  else
    t[2] = ("Comprar %d por %s no total.%s"):format(o.qtd, ns.Dinheiro(o.custo), o.max > 1 and " Máximo: " .. o.max .. "." or "")
  end
  if o.gastar then
    local dica = ("Sugestão: gastar até %s aqui (%d%% do seu ouro)"):format(ns.Dinheiro(o.gastar), PARTE[o.confianca] * 100)
    if o.max > 1 and o.sugerido > 0 then dica = dica .. (", ou %d un."):format(o.sugerido) else dica = dica .. "." end
    if o.custo > o.gastar then dica = "|cffffb060" .. dica .. " Você está acima; a escolha é sua.|r" end
    t[2] = t[2] .. "\n" .. dica
  end
  if o.confianca == "certo" then
    t[3] = ("Ganho: %s. O vendedor paga %s cada, então não depende de revender."):format(ns.Dinheiro(o.ganho), ns.Dinheiro(o.vendedor))
  elseif o.confianca == "usar" then
    t[3] = ("Para usar em %s. Economia: %s sobre o preço normal, de %s cada (%d scans)."):format(o.uso, ns.Dinheiro(o.ganho), ns.Dinheiro(o.unidade), o.scans)
  else
    t[3] = ("Ganho possível: %s, revendendo a %s cada (já sem a taxa; sem contar o depósito)."):format(ns.Dinheiro(o.ganho), ns.Dinheiro(o.revenda))
    local base = ("%d outros anúncios e %d scans anteriores"):format(o.outros or 0, o.scans or 0)
    t[4] = o.confianca == "boa" and ("Base: " .. base .. ".") or ("|cffffb060Base fraca: só " .. base .. ". Pode não vender por isso.|r")
  end
  local sobra = (o.sobra or 0) + (o.revenda and o.max - o.qtd or 0)
  if sobra > 0 then t[#t + 1] = ("Ainda sobram %d baratos: espere acabarem para revender."):format(sobra) end
  local dia = o.revenda and ns.Vendas.PorDia(o.itemID)
  if dia then t[#t + 1] = ("Saem cerca de %s por dia (estimativa)."):format(ns.Vendas.Numero(dia)) .. (o.qtd > dia and " Pode demorar para vender tudo." or "") end
  if o.revenda and o.custo > GetMoney() * 0.9 then t[#t + 1] = "|cffffb060Leva quase todo o seu ouro, e anunciar cobra depósito.|r" end
  if o.uso and o.confianca ~= "usar" then t[#t + 1] = "Sua profissão também usa: " .. o.uso .. "." end
  if (o.iguais or 0) > 0 then t[#t + 1] = ("Há mais %d por preço parecido ou menor: eles competem com a sua revenda."):format(o.iguais) end
  return table.concat(t, "\n")
end

function O.Aviso()
  local x = compra
  if not x then return nil end
  if x.fase == "conferindo" then return "Conferindo o preço de novo..." end
  if x.fase == "enviada" then return x.o.tipo == "lance" and "Enviando o lance..." or "Comprando..." end
  if x.o.tipo == "lance" then
    return ("|cff60e060Confirmar: lance de %s em %s?|r O dinheiro sai agora. Aperte de novo."):format(ns.Dinheiro(x.custo), x.o.info.nome)
  end
  return ("|cff60e060Confirmar: comprar %dx %s por %s no total?|r Aperte de novo."):format(x.qtd, x.o.info.nome, ns.Dinheiro(x.custo))
end

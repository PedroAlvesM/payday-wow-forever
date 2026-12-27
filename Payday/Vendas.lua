-- O que mais vende.
-- Mercado: ESTIMATIVA. O jogo não informa as vendas dos outros; conto o que sumiu entre dois scans
-- completos. Anúncio vencido ou cancelado também some, e reposição esconde venda.
-- Suas vendas: valor REAL, lido das notas de venda do correio.
local _, ns = ...
local V = { minhas = false, porUnidade = false }
ns.Vendas = V

local MIN_HORAS, MIN_VEZES, MOSTRAR = 3, 2, 50

---------------------------------------------------------------- mercado
-- Chamado no fim de cada scan completo, antes de os números novos entrarem.
function V.AoEscanear(d, v)
  d.saida, d.saidaHoras = d.saida or {}, d.saidaHoras or 0
  local horas = d.completo and (time() - d.completo) / 3600
  -- Depois de 24 h todo anúncio antigo já venceu: a diferença não diz mais nada.
  if horas and horas > 0 and horas <= 24 then
    for id, antes in pairs(d.qtd) do
      local sumiu = antes - (v.qtd[id] or 0)
      if sumiu > 0 then
        local s = d.saida[id] or { 0, 0 }
        s[1], s[2] = s[1] + sumiu, s[2] + 1
        d.saida[id] = s
      end
    end
    d.saidaHoras = d.saidaHoras + horas
    if d.saidaHoras > 168 then -- depois de uma semana medida, o passado pesa metade
      d.saidaHoras = d.saidaHoras / 2
      for _, s in pairs(d.saida) do s[1] = s[1] / 2 end
    end
  end
  d.completo = time()
end

-- Unidades por dia, estimadas. nil = ainda não medi o bastante.
function V.PorDia(id)
  local d = ns.Mercado.Dados()
  local s = d.saida and d.saida[id]
  if not s or s[2] < MIN_VEZES or d.saidaHoras < MIN_HORAS then return nil end
  return s[1] / d.saidaHoras * 24
end

local function Numero(n) return n >= 10 and tostring(math.floor(n + 0.5)) or (("%.1f"):format(n):gsub("%.", ",")) end
V.Numero = Numero

local function Mercado()
  local d, t = ns.Mercado.Dados(), {}
  for id in pairs(d.saida or {}) do
    local dia, preco = V.PorDia(id), d.preco[id]
    if dia and preco then t[#t + 1] = { id = id, dia = dia, preco = preco, peso = V.porUnidade and dia or dia * preco } end
  end
  table.sort(t, function(a, b) if a.peso ~= b.peso then return a.peso > b.peso end return a.id < b.id end)
  local lista = {}
  for i = 1, math.min(#t, MOSTRAR) do
    local info = ns.InfoItem(t[i].id) -- se faltar, o jogo carrega e a tela se refaz
    if info then
      lista[#lista + 1] = { chave = "giro:" .. t[i].id, itemID = t[i].id, info = info, link = info.link, total = 1,
        preco = t[i].preco, dia = t[i].dia, rotulo = "~" .. Numero(t[i].dia) .. " por dia" }
    end
  end
  return lista
end

---------------------------------------------------------------- suas vendas
local function Minhas()
  local lista = {}
  for nome, x in pairs(ns.char.vendas.itens) do
    lista[#lista + 1] = { chave = "minha:" .. nome, info = ns.InfoItem(nome) or { nome = nome, icone = 134400 }, link = nome, total = 1,
      preco = x.recebido, venda = x, rotulo = x.qtd .. (x.qtd == 1 and " vendido" or " vendidos") }
  end
  table.sort(lista, function(a, b)
    local pa, pb = V.porUnidade and a.venda.qtd or a.preco, V.porUnidade and b.venda.qtd or b.preco
    if pa ~= pb then return pa > pb end
    return a.chave < b.chave
  end)
  return lista
end

-- O correio não numera as cartas. Reconheço cada nota por item, valor, quantidade e hora de vencimento,
-- para não contar a mesma venda de novo quando a caixa atualiza.
local function LerCorreio()
  if not ns.char then return end
  local vendas, agora, vez = ns.char.vendas, time(), {}
  for i = #vendas.vistas, 1, -1 do
    if vendas.vistas[i].fim < agora - 3600 then table.remove(vendas.vistas, i) end
  end
  for i = 1, GetInboxNumItems() do
    local tipo, nome, _, valor, _, deposito, taxa, _, _, _, qtd = GetInboxInvoiceInfo(i)
    if tipo == "seller" and nome then
      local _, _, _, _, dinheiro, _, dias = GetInboxHeaderInfo(i)
      qtd = qtd and qtd > 0 and qtd or 1
      local k, fim = nome .. "|" .. valor .. "|" .. qtd, agora + (dias or 30) * 86400
      local nota
      for _, n in ipairs(vendas.vistas) do
        if n.k == k and math.abs(n.fim - fim) < 300 then nota = n break end
      end
      if not nota then
        nota = { k = k, fim = fim, n = 0 }
        vendas.vistas[#vendas.vistas + 1] = nota
      end
      vez[nota] = (vez[nota] or 0) + 1
      if vez[nota] > nota.n then
        nota.n = vez[nota]
        -- O dinheiro da carta traz o depósito de volta, que não é venda.
        local recebido = dinheiro and dinheiro > 0 and dinheiro - (deposito or 0) or valor - (taxa or 0)
        local x = vendas.itens[nome] or { qtd = 0, vezes = 0, recebido = 0 }
        x.qtd, x.vezes, x.recebido, x.ultima = x.qtd + qtd, x.vezes + 1, x.recebido + math.max(0, recebido), agora
        vendas.itens[nome] = x
      end
    end
  end
end
ns.Ouvir("MAIL_INBOX_UPDATE", LerCorreio)

---------------------------------------------------------------- tela
function V.Lista() return V.minhas and Minhas() or Mercado() end
function V.Titulo() return V.minhas and "Payday: suas vendas" or "Payday: mais vendidos (estimativa)" end

function V.Situacao()
  if V.minhas then return "das notas do correio" end
  local v = ns.Mercado.Varrendo()
  if v then return ("escaneando... %d itens"):format(v.itens) end
  return ("medido em %s h de mercado"):format(Numero(ns.Mercado.Dados().saidaHoras or 0))
end

function V.Vazio()
  if V.minhas then return "Nenhuma venda registrada. Abra o correio antes de recolher o dinheiro: é de lá que eu leio." end
  return ("Ainda não medi o bastante. Preciso de pelo menos 3 scans completos, somando %d horas ou mais, sem passar de 24 h entre um e outro."):format(MIN_HORAS)
end

function V.Detalhe(g)
  local ordem = "Ordem: " .. (V.porUnidade and "quantidade" or "dinheiro") .. "."
  if g.venda then
    local x = g.venda
    return ("%s\nVocê vendeu %d em %d vendas e recebeu %s, já sem a taxa.\nMédia de %s cada. Última nota lida %s.\n%s"):format(
      g.info.nome, x.qtd, x.vezes, ns.Dinheiro(x.recebido), ns.Dinheiro(x.recebido / x.qtd), ns.Idade(x.ultima), ordem)
  end
  local d = ns.Mercado.Dados()
  local t = { g.link, ("Saem cerca de %s por dia. Menor preço: %s. À venda no último scan: %d."):format(Numero(g.dia), ns.Dinheiro(g.preco), d.qtd[g.itemID] or 0),
    "|cffffb060Estimativa: conta o que sumiu do leilão, e anúncio vencido ou cancelado também some.|r" }
  local x = ns.char.vendas.itens[g.info.nome]
  if x then t[#t + 1] = ("Você já vendeu %d e recebeu %s."):format(x.qtd, ns.Dinheiro(x.recebido)) end
  t[#t + 1] = ordem
  return table.concat(t, "\n")
end

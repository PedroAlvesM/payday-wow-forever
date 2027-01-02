-- O que mais vende.
-- Mercado: ESTIMATIVA. O jogo não informa as vendas dos outros; conto o que sumiu entre dois scans
-- completos. Anúncio vencido ou cancelado também some, e reposição esconde venda.
-- Suas vendas: valor REAL, lido das notas de venda do correio.
local _, ns = ...
local V = { minhas = false, porUnidade = false }
ns.Vendas = V

local MIN_HORAS, MIN_VEZES, MOSTRAR = 3, 2, 50
local DIA, BLOCO = 86400, 2 * 3600 -- os scans seguidos somam num bloco de até umas 2 h

---------------------------------------------------------------- mercado
-- Chamado no fim de cada scan completo, antes de os números novos entrarem.
function V.AoEscanear(d, v)
  d.saida, d.saidaHoras = d.saida or {}, d.saidaHoras or 0
  local horas = d.completo and (time() - d.completo) / 3600
  -- Depois de 24 h todo anúncio antigo já venceu: a diferença não diz mais nada.
  if horas and horas > 0 and horas <= 24 then
    -- d.blocos: o que sumiu, com a hora, para responder pelas últimas 24 h.
    d.blocos = d.blocos or {}
    while d.blocos[1] and d.blocos[1].de < time() - DIA do table.remove(d.blocos, 1) end
    local b = d.blocos[#d.blocos]
    if not b or b.ate ~= d.completo or b.ate - b.de >= BLOCO then
      b = { de = d.completo, n = 0, itens = {} }
      d.blocos[#d.blocos + 1] = b
    end
    b.ate, b.n = time(), b.n + 1
    for id, antes in pairs(d.qtd) do
      local sumiu = antes - (v.qtd[id] or 0)
      if sumiu > 0 then
        local s = d.saida[id] or { 0, 0 }
        s[1], s[2] = s[1] + sumiu, s[2] + 1
        d.saida[id] = s
        b.itens[id] = (b.itens[id] or 0) + sumiu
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

-- Quantos sumiram nas últimas 24 h e em quantas horas medidas. nil = poucos scans nesse tempo.
function V.Sumiu(id)
  local n, vezes, horas = 0, 0, 0
  for _, b in ipairs(ns.Mercado.Dados().blocos or {}) do
    if b.de >= time() - DIA then n, vezes, horas = n + (b.itens[id] or 0), vezes + b.n, horas + (b.ate - b.de) / 3600 end
  end
  if vezes < MIN_VEZES or horas < MIN_HORAS then return nil end
  return n, horas
end

local function Numero(n) return n >= 10 and ns.Milhar(n + 0.5) or (("%.1f"):format(n):gsub("%.", ",")) end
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
-- vistas: as já contadas; vez: quantas iguais apareceram nesta leitura.
function V.CartaNova(vistas, vez, k, fim)
  for i = #vistas, 1, -1 do if vistas[i].fim < time() - 3600 then table.remove(vistas, i) end end
  local nota
  for _, n in ipairs(vistas) do if n.k == k and math.abs(n.fim - fim) < 300 then nota = n break end end
  if not nota then
    nota = { k = k, fim = fim, n = 0 }
    vistas[#vistas + 1] = nota
  end
  vez[nota] = (vez[nota] or 0) + 1
  if vez[nota] <= nota.n then return false end
  nota.n = vez[nota]
  return true
end
local function LerCorreio()
  if not ns.char then return end
  local vendas, agora, vez = ns.char.vendas, time(), {}
  for i = 1, GetInboxNumItems() do
    local tipo, nome, _, valor, _, deposito, taxa, _, _, _, qtd = GetInboxInvoiceInfo(i)
    if tipo == "seller" and nome then
      local _, _, _, _, dinheiro, _, dias = GetInboxHeaderInfo(i)
      qtd = qtd and qtd > 0 and qtd or 1
      local k, fim = nome .. "|" .. valor .. "|" .. qtd, agora + (dias or 30) * 86400
      if V.CartaNova(vendas.vistas, vez, k, fim) then
        -- O dinheiro da carta traz o depósito de volta, que não é venda.
        local recebido = dinheiro and dinheiro > 0 and dinheiro - (deposito or 0) or valor - (taxa or 0)
        local comprados, custo = ns.Compras.Vendi(nome, qtd) -- antes de somar a venda
        local x = vendas.itens[nome] or { qtd = 0, vezes = 0, recebido = 0 }
        x.qtd, x.vezes, x.recebido, x.ultima = x.qtd + qtd, x.vezes + 1, x.recebido + math.max(0, recebido), agora
        -- O resultado de verdade só existe para o que foi comprado.
        if comprados > 0 then
          x.comprados, x.custo = (x.comprados or 0) + comprados, (x.custo or 0) + custo
          x.recebidoComprados = (x.recebidoComprados or 0) + math.max(0, recebido) * comprados / qtd
        end
        vendas.itens[nome] = x
      end
    end
  end
end
ns.Ouvir("MAIL_INBOX_UPDATE", LerCorreio)

-- Tudo o que você já recebeu de vendas, sem a taxa e sem o depósito que volta.
function V.Ganho()
  local total, vezes = 0, 0
  for _, x in pairs(ns.char.vendas.itens) do total, vezes = total + x.recebido, vezes + x.vezes end
  return total, vezes
end

---------------------------------------------------------------- tela
function V.Lista() return V.minhas and Minhas() or Mercado() end
function V.Titulo() return V.minhas and "Payday: suas vendas" or "Payday: o que mais sai (estimativa)" end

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
  local t = { g.link, ("Saída estimada: ~%s por dia. Menor preço: %s. À venda no último scan: %d."):format(Numero(g.dia), ns.Dinheiro(g.preco), d.qtd[g.itemID] or 0),
    "|cffffb060Estimativa: conta o que sumiu do leilão, e anúncio vencido ou cancelado também some.|r" }
  local x = ns.char.vendas.itens[g.info.nome]
  if x then t[#t + 1] = ("Você já vendeu %d e recebeu %s."):format(x.qtd, ns.Dinheiro(x.recebido)) end
  t[#t + 1] = ordem
  return table.concat(t, "\n")
end

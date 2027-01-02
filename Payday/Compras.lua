-- Quanto você pagou da última vez em cada item, para saber se o anúncio dá lucro ou prejuízo.
-- Vem da aba Oportunidades de compra, na hora, e das notas de compra do correio (outras compras e lances vencidos).
local _, ns = ...
local C = {}
ns.Compras = C

local VALIDADE = 30 -- dias que uma carta do leilão fica no correio

-- Só a compra mais recente fica. A carta da mesma compra chega segundos depois, com o mesmo valor.
function C.Registrar(id, qtd, total, quando)
  if not id or not qtd or qtd < 1 or not total or total <= 0 then return end
  local antes = ns.char.compras[id]
  if antes and quando <= antes.quando + 60 then return end
  ns.char.compras[id] = { qtd = qtd, total = total, quando = quando }
end

function C.Ultima(id)
  local x = ns.char.compras[id]
  return x and x.total / x.qtd, x and x.quando, x and x.qtd
end

-- Lotes: cada compra que ainda não foi vendida, da mais velha à mais nova. É deles que sai a média.
-- Até a 0.9.30 só a última compra de cada item ficava guardada: ela é o primeiro lote.
local function Lotes()
  local t = ns.char.lotes
  if not t then
    t = {}
    ns.char.lotes = t
    for id, x in pairs(ns.char.compras) do
      local info = ns.InfoItem(id)
      local venda = info and ns.char.vendas.itens[info.nome]
      local resta = x.qtd - (venda and venda.ultima > x.quando and venda.qtd or 0)
      if resta > 0 then t[id] = { { qtd = resta, total = x.total / x.qtd * resta, quando = x.quando } } end
    end
  end
  return t
end
local function Juntar(id, qtd, total, quando)
  if not id or qtd < 1 or total <= 0 then return end
  local t = Lotes()
  local l = t[id] or {}
  t[id] = l
  local i = #l + 1
  while i > 1 and l[i - 1].quando > quando do i = i - 1 end
  table.insert(l, i, { qtd = qtd, total = total, quando = quando })
end

-- Vendeu: sai primeiro o que foi comprado há mais tempo. A nota do correio só traz o nome.
-- Devolve quantos destes tinham sido comprados e quanto custaram.
function C.Vendi(nome, qtd)
  local t = Lotes()
  local comprados, custo = 0, 0
  for id, l in pairs(t) do
    local info = ns.InfoItem(id)
    if info and info.nome == nome then
      while qtd > 0 and l[1] do
        local n = math.min(qtd, l[1].qtd)
        comprados, custo = comprados + n, custo + l[1].total * n / l[1].qtd
        l[1].total = l[1].total * (l[1].qtd - n) / l[1].qtd
        l[1].qtd, qtd = l[1].qtd - n, qtd - n
        if l[1].qtd <= 0 then table.remove(l, 1) end
      end
      if #l == 0 then t[id] = nil end
      break
    end
  end
  return comprados, custo
end

-- Quanto você pagou por unidade, em média, e em quantas compras. nil = não comprou ou já vendeu tudo.
function C.Media(id)
  local l = Lotes()[id]
  if not l then return nil end
  local qtd, total = 0, 0
  for _, x in ipairs(l) do qtd, total = qtd + x.qtd, total + x.total end
  return math.floor(total / qtd + 0.5), #l
end

-- O menor preço de anúncio que devolve o que você pagou, já sem a taxa.
function C.Minimo(pago)
  local passo = C_AuctionHouse.SupportsCopperValues() and 1 or 100
  local p = math.ceil(pago / passo) * passo
  while math.floor(p * (1 - ns.Mercado.TAXA)) < pago do p = p + passo end
  return p
end

-- O que mostrar como preço pago: { nome, valor }
function C.Pago(id)
  local media, vezes = C.Media(id)
  if media and vezes > 1 then return "Você pagou em média", media end
  return "Última compra", media or C.Ultima(id)
end

-- Lucro (ou prejuízo, negativo) por unidade vendendo a este preço, já sem a taxa. nil = nada comprado.
function C.Resultado(id, preco)
  local pago = C.Media(id)
  return pago and preco and math.floor(preco * (1 - ns.Mercado.TAXA)) - pago or nil
end

function C.Texto(r)
  return r < 0 and "prejuízo de " .. ns.Dinheiro(-r) or r > 0 and "lucro de " .. ns.Dinheiro(r) or "nem lucro nem prejuízo"
end

function C.Frase(id, preco)
  local pago, quando = C.Ultima(id)
  if not pago then return nil end
  local r = C.Resultado(id, preco)
  local media, vezes = C.Media(id)
  return ("Última compra: %s cada, %s."):format(ns.Dinheiro(pago), ns.Idade(quando))
    .. (media and vezes > 1 and (" Em média, você pagou %s."):format(ns.Dinheiro(media)) or "")
    .. (r and (" Neste preço: %s cada, já sem a taxa."):format(C.Texto(r)) or "")
end

---------------------------------------------------------------- quanto você já gastou
-- A compra feita pelo Payday entra na hora e fica à espera da carta, para a carta não contar de novo.
local JUNTO = 3600 -- a carta da compra chega logo
local function Somar(g, id, nome, qtd, total, quando)
  g.total, g.vezes = g.total + total, g.vezes + 1
  g.espera[#g.espera + 1] = { id = id, nome = nome, qtd = qtd, total = total, quando = quando }
end
local function Gasto()
  local g = ns.char.gasto
  if not g then
    g = { total = 0, vezes = 0, desde = time(), espera = {}, vistas = {} }
    ns.char.gasto = g
    -- Antes desta versão só a última compra de cada item ficava guardada.
    for id, x in pairs(ns.char.compras) do Somar(g, id, nil, x.qtd, x.total, x.quando) end
  end
  return g
end
function C.Gastar(id, nome, qtd, total, quando)
  Somar(Gasto(), id, nome, qtd, total, quando)
  Juntar(id, qtd, total, quando)
end
function C.Gasto() local g = Gasto() return g.total, g.vezes, g.desde end

-- Cartas novas de compra: primeiro as de valor igual ao que espera; depois as que são parte dele.
local function Conciliar(cartas)
  local g = Gasto()
  for i = #g.espera, 1, -1 do if g.espera[i].quando < time() - (VALIDADE + 1) * 86400 then table.remove(g.espera, i) end end
  for passo = 1, 2 do
    for _, c in ipairs(cartas) do
      for i, e in ipairs(g.espera) do
        local mesma = not c.feita and (c.id and c.id == e.id or not c.id and c.nome == e.nome) and math.abs(c.quando - e.quando) < JUNTO
        if mesma and (passo == 2 and c.qtd <= e.qtd or c.qtd == e.qtd and c.total == e.total) then
          c.feita, e.qtd = true, e.qtd - c.qtd
          if e.qtd <= 0 then table.remove(g.espera, i) end
          break
        end
      end
    end
  end
  for _, c in ipairs(cartas) do
    if not c.feita then
      g.total, g.vezes = g.total + c.total, g.vezes + 1
      Juntar(c.id, c.qtd, c.total, c.quando)
    end
  end
end

ns.Ouvir("MAIL_INBOX_UPDATE", function()
  if not ns.char then return end
  local vistas, vez, cartas = Gasto().vistas, {}, {}
  Lotes() -- antes de Registrar, para a carta nova não entrar duas vezes
  for i = 1, GetInboxNumItems() do
    local tipo, nome, _, pago, _, _, _, _, _, _, qtd = GetInboxInvoiceInfo(i)
    if tipo == "buyer" then
      local _, id = GetInboxItem(i, 1)
      if not id and nome then -- já pegou o item e a carta ficou
        local info = ns.InfoItem(nome)
        id = info and info.link and tonumber(info.link:match("item:(%d+)"))
      end
      local _, _, _, _, _, _, dias = GetInboxHeaderInfo(i)
      local quando = math.floor(time() - (VALIDADE - math.min(dias or VALIDADE, VALIDADE)) * 86400)
      qtd = qtd and qtd > 0 and qtd or 1
      C.Registrar(id, qtd, pago, quando)
      if pago and pago > 0 and ns.Vendas.CartaNova(vistas, vez, (nome or id or "?") .. "|" .. pago .. "|" .. qtd, quando + VALIDADE * 86400) then
        cartas[#cartas + 1] = { id = id, nome = nome, qtd = qtd, total = pago, quando = quando }
      end
    end
  end
  Conciliar(cartas)
  ns.Painel.InicioMudou()
end)

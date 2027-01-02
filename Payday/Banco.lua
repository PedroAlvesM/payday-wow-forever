-- O que há no banco. O jogo só mostra o banco com ele aberto: guardo o que vi e de quando é.
local _, ns = ...
local B = {}
ns.Banco = B

local aberto

-- Onde cada banco fica guardado: o do personagem é só dele; o da conta vale para todos.
local function Guardar(conta, leitura)
  if conta then ns.db.bancoConta = leitura else ns.char.banco = leitura end
end
local function Guardados() return { ns.char.banco or false, ns.db.bancoConta or false } end

-- Lê um banco inteiro. nil = o jogo não deixou ler: fica valendo a leitura anterior.
local function Ler(tipo)
  if not C_Bank.CanViewBank(tipo) then return nil end
  local itens, grupos, espacos = {}, {}, 0
  for _, aba in ipairs(C_Bank.FetchPurchasedBankTabData(tipo) or {}) do
    local n = C_Container.GetContainerNumSlots(aba.ID) or 0
    espacos = espacos + n
    for espaco = 1, n do
      local c = C_Container.GetContainerItemInfo(aba.ID, espaco)
      if c and c.itemID then
        local classe = select(6, C_Item.GetItemInfoInstant(c.itemID))
        local chave = ((classe == 2 or classe == 4) and c.hyperlink or c.itemID) .. (c.isBound and ":v" or "")
        local g = grupos[chave]
        if not g then
          g = { itemID = c.itemID, link = c.hyperlink, preso = c.isBound or nil, qtd = 0 }
          grupos[chave] = g
          itens[#itens + 1] = g
        end
        g.qtd = g.qtd + (c.stackCount or 1)
      end
    end
  end
  if espacos == 0 then return nil end
  return { quando = time(), itens = itens }
end

local function Atualizar()
  if not aberto or not ns.db then return end
  for _, tipo in ipairs({ Enum.BankType.Character, Enum.BankType.Account }) do
    local leitura = Ler(tipo)
    if leitura then Guardar(tipo == Enum.BankType.Account, leitura) end
  end
  ns.Painel.BancoMudou()
end

ns.Ouvir("BANKFRAME_OPENED", function()
  aberto = true
  Atualizar()
  C_Timer.After(0.5, Atualizar) -- os espaços podem chegar um pouco depois da janela
end)
ns.Ouvir("BANKFRAME_CLOSED", function() aberto = nil end)
for _, evento in ipairs({ "BAG_UPDATE_DELAYED", "PLAYERBANKSLOTS_CHANGED", "PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED", "BANK_TABS_CHANGED" }) do
  ns.Ouvir(evento, Atualizar)
end

-- Quantos deste item há no banco e de quando é a leitura mais velha que entrou na conta.
function B.Quantos(id)
  local n, quando = 0, nil
  for _, b in ipairs(Guardados()) do
    for _, i in ipairs(b and b.itens or {}) do
      if i.itemID == id then n, quando = n + i.qtd, math.min(quando or b.quando, b.quando) end
    end
  end
  return n, quando
end

-- Quando vi o banco do personagem (ou, sem ele, o da conta) pela última vez.
function B.Quando()
  local g = Guardados()
  return g[1] and g[1].quando or g[2] and g[2].quando or nil
end

-- Linhas para o fim da lista da bolsa. Só consulta: não têm lugar na bolsa, então nada aqui pode ser anunciado.
function B.Lista()
  local lista, ja = {}, {}
  for n, b in ipairs(Guardados()) do
    for _, i in ipairs(b and b.itens or {}) do
      local info = ns.InfoItem(i.link or i.itemID)
      if info and not ns.LixoIgnorado(i.itemID, info.qualidade) and ns.Veredito.Vendavel(i.itemID, info, i.preso) then
        -- A bolsa já cobre a reserva da profissão primeiro; o banco, o que faltar.
        local tem = ja[i.itemID] or C_Item.GetItemCount(i.itemID) or 0
        ja[i.itemID] = tem + i.qtd
        local v = ns.Veredito.Avaliar(i.itemID, info, i.preso, i.qtd, tem)
        v.motivo = v.motivo .. (n == 2 and "\nEstá no banco da conta" or "\nEstá no banco") .. ": para usar, vender ou anunciar, retire de lá antes."
        lista[#lista + 1] = { chave = "banco:" .. n .. ":" .. (info.equipavel and i.link or i.itemID) .. (i.preso and ":v" or ""),
          itemID = i.itemID, link = i.link, info = info, vinculado = i.preso or false, total = i.qtd, banco = b.quando, veredito = v }
      end
    end
  end
  local ordem = ns.Veredito.ORDEM
  table.sort(lista, function(a, b)
    local oa, ob = ordem[a.veredito.codigo], ordem[b.veredito.codigo]
    if oa ~= ob then return oa < ob end
    local va = (a.veredito.leilao or a.info.vendedor) * a.total
    local vb = (b.veredito.leilao or b.info.vendedor) * b.total
    if va ~= vb then return va > vb end
    return a.chave < b.chave
  end)
  return lista
end

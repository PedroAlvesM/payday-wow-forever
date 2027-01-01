-- O que compensa fazer: preço de venda menos o custo do material, para as receitas que você sabe.
-- Só mostra a conta. Quem fabrica é você, na janela da profissão.
local _, ns = ...
local F = {}
ns.Fabrica = F

F.ROTULO = {
  compensa = { "COMPENSA", 0.35, 0.85, 0.35 },
  tendo    = { "SE JÁ TIVER", 0.40, 0.70, 1.00 },
  incerto  = { "PREÇO INCERTO", 1.00, 0.69, 0.38 },
  nao      = { "NÃO COMPENSA", 0.85, 0.45, 0.40 },
  sem      = { "FALTA PREÇO", 0.70, 0.70, 0.70 },
}
local ORDEM = { compensa = 1, tendo = 2, incerto = 3, nao = 4, sem = 5 }
local PONTO = { [0] = "Sim", [1] = "Quase sempre", [2] = "Às vezes", [3] = "Não" }

---------------------------------------------------------------- loja
-- Fio, sal e frasco se compram no vendedor. O preço só aparece na loja, então anoto ao passar por ela.
local function LerLoja()
  if not ns.db then return end
  for i = 1, GetMerchantNumItems() do
    local x, id = C_MerchantFrame.GetItemInfo(i), GetMerchantItemID(i)
    -- Estoque limitado (numAvailable >= 0) não serve de preço: acaba.
    if x and id and x.numAvailable == -1 and not x.hasExtendedCost and x.price > 0 then
      ns.db.loja[id] = x.price / math.max(1, x.stackCount)
    elseif x and id and x.numAvailable >= 0 and not x.hasExtendedCost and x.price > 0 then
      ns.db.limitado[id] = x.price / math.max(1, x.stackCount)
    end
  end
end
ns.Ouvir("MERCHANT_SHOW", LerLoja)
ns.Ouvir("MERCHANT_UPDATE", LerLoja)

---------------------------------------------------------------- conta
-- Quanto sai uma unidade do material pelo caminho mais barato: vendedor, leilão ou fazendo.
local function Custo(id, fazem, caminho)
  local melhor, origem = ns.db.loja[id], "vendedor"
  local leilao = ns.Mercado.Preco(id)
  if leilao and (not melhor or leilao < melhor) then melhor, origem = leilao, "leilão" end
  local f = fazem[id]
  if f and not caminho[id] then
    caminho[id] = true
    local soma = 0
    for m, qtd in pairs(f.mats) do
      local c = Custo(m, fazem, caminho)
      if not c then soma = nil break end
      soma = soma + c * qtd
    end
    caminho[id] = nil
    local cada = soma and soma > 0 and soma / math.max(1, f.rende or 1)
    if cada and (not melhor or cada < melhor) then melhor, origem = cada, "você faz" end
  end
  return melhor, origem
end

-- O que uma unidade rende para você, já sem a taxa.
local function Rende(id, preso)
  local info = ns.InfoItem(id)
  if not info then return nil end
  local leilao, aVenda = ns.Mercado.Preco(id)
  local liquido = leilao and not preso and math.floor(leilao * (1 - ns.Mercado.TAXA)) or 0
  if liquido > info.vendedor then return liquido, "leilão", aVenda or 0 end
  return info.vendedor, "vendedor"
end

local function Avaliar(f, prof, fazem)
  local info = f.faz and ns.InfoItem(f.faz)
  if not info then return nil end
  local rende = math.max(1, f.rende or 1)
  local preso = select(14, C_Item.GetItemInfo(f.faz)) == 1
  local cada, onde, aVenda = Rende(f.faz, preso)
  local r = { chave = "fazer:" .. prof.id .. ":" .. f.nome .. ":" .. f.faz, itemID = f.faz, info = info, link = info.link, total = rende,
    f = f, prof = prof, venda = cada * rende, onde = onde, aVenda = aVenda, custo = 0, material = 0, mats = {}, falta = {} }
  for id, qtd in pairs(f.mats) do
    local c, origem = Custo(id, fazem, { [f.faz] = true })
    local m = ns.InfoItem(id)
    local x = { id = id, nome = m and m.nome or "item " .. id, qtd = qtd, custo = c, origem = origem }
    r.mats[#r.mats + 1] = x
    if c then r.custo = r.custo + c * qtd else r.falta[#r.falta + 1] = x.nome end
    r.material = r.material + (Rende(id) or 0) * qtd
    r.agora = math.min(r.agora or math.huge, math.floor((C_Item.GetItemCount(id) or 0) / qtd))
  end
  if #r.mats == 0 then return nil end
  table.sort(r.mats, function(a, b) return a.id < b.id end)
  table.sort(r.falta)
  r.custo = math.ceil(r.custo)
  r.lucro = r.venda - r.custo
  if #r.falta > 0 then r.codigo, r.lucro = "sem", nil
  -- Um anúncio solto pode pedir qualquer coisa: não é preço de mercado.
  elseif r.lucro > 0 and onde == "leilão" and (aVenda <= 2 or (aVenda < 10 and r.venda > r.custo * 10)) then r.codigo = "incerto"
  elseif r.lucro > 0 then r.codigo = "compensa"
  elseif r.venda > r.material then r.codigo = "tendo"
  else r.codigo = "nao" end
  return r
end

function F.Lista()
  local lista, fazem = {}, {}
  F.receitas = 0
  for id in pairs(ns.Profissoes.Lista()) do
    for _, f in ipairs((ns.char.receitas[id] or {}).feitas or {}) do
      F.receitas = F.receitas + 1
      if f.faz and not fazem[f.faz] then fazem[f.faz] = f end
    end
  end
  if not ns.Mercado.Dados().quando then return lista end
  for id, prof in pairs(ns.Profissoes.Lista()) do
    for _, f in ipairs((ns.char.receitas[id] or {}).feitas or {}) do
      local r = Avaliar(f, prof, fazem)
      if r then lista[#lista + 1] = r end
    end
  end
  table.sort(lista, function(a, b)
    if a.codigo ~= b.codigo then return ORDEM[a.codigo] < ORDEM[b.codigo] end
    local pa, pb = a.codigo == "tendo" and a.venda - a.material or a.lucro or 0, b.codigo == "tendo" and b.venda - b.material or b.lucro or 0
    if pa ~= pb then return pa > pb end
    return a.chave < b.chave
  end)
  return lista
end

---------------------------------------------------------------- tela
function F.Valor(n) return n < 0 and "-" .. ns.Dinheiro(-n) or ns.Dinheiro(n) end

function F.Vazio()
  if F.receitas == 0 then return "Ainda não li as suas receitas. Abra uma vez a janela de cada profissão." end
  if not ns.Mercado.Dados().quando then return "Ainda não tenho os preços. Escaneie o leilão para eu fazer a conta." end
  return "Nenhuma das suas receitas faz um item que dê para vender."
end

function F.Situacao()
  local v = ns.Mercado.Varrendo()
  if v then return ("escaneando... %d itens"):format(v.itens) end
  local falta = ns.Profissoes.FaltaLer()
  if #falta > 0 and F.receitas > 0 then return "abra a janela de: " .. table.concat(falta, ", ") end
  return "preços: " .. ns.Idade(ns.Mercado.Dados().quando)
end

function F.Cartao(r)
  local a = F.ROTULO[r.codigo]
  local frase
  if r.codigo == "compensa" then
    frase = r.onde == "leilão" and "Vale fazer e anunciar." or "Vale fazer e vender no vendedor."
    if r.venda > r.material then frase = frase .. (" Rende %s a mais que vender só o material."):format(ns.Dinheiro(r.venda - r.material)) end
  elseif r.codigo == "tendo" then
    frase = ("Comprar o material dá prejuízo. Se você já tem, fazer rende %s a mais que vender o material."):format(ns.Dinheiro(r.venda - r.material))
  elseif r.codigo == "incerto" then
    frase = ("Só há %d à venda, então o preço pode não ser real. Confira antes de fazer vários."):format(r.aVenda)
  elseif r.codigo == "nao" then frase = "Não vale fazer para vender: o material rende igual ou mais sozinho."
  else frase = ("Falta o preço de: %s. Se um vendedor vende, abra a loja dele uma vez."):format(table.concat(r.falta, ", ")) end
  local t = {}
  for _, m in ipairs(r.mats) do
    t[#t + 1] = ("%d %s"):format(m.qtd, m.nome) .. (m.custo and (" (%s, %s)"):format(ns.Dinheiro(math.ceil(m.custo * m.qtd)), m.origem) or "")
  end
  local verde, vermelho = { 0.45, 0.90, 0.45 }, { 1, 0.60, 0.50 }
  local c = { nome = (r.link or r.info.nome) .. (r.total > 1 and " x" .. r.total or ""), selo = a[1], cor = { a[2], a[3], a[4] },
    frase = frase .. "\nMaterial: " .. table.concat(t, ", ") .. "." }
  c.quadros = {
    { "Lucro por vez", r.lucro and F.Valor(r.lucro) or "não sei", r.lucro and (r.lucro > 0 and verde or vermelho) },
    { "Custo do material", r.lucro and ns.Dinheiro(r.custo) or "não sei" },
    { "Você recebe", ns.Dinheiro(r.venda) }, { "Vende melhor no", r.onde },
    { "Só vender o material", ns.Dinheiro(r.material) }, { "Dá para fazer agora", r.agora },
    { "À venda no leilão", r.aVenda or select(2, ns.Mercado.Preco(r.itemID)) or 0 }, { "Dá ponto", PONTO[r.f.cor] or "Não" },
  }
  local dia = ns.Vendas.PorDia(r.itemID)
  c.nota = r.prof.nome .. ". Já sem a taxa; não conta o depósito." .. (dia and (" Saída estimada: ~%s por dia."):format(ns.Vendas.Numero(dia)) or "")
  return c
end

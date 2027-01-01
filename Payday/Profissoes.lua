-- Profissões do personagem e os materiais que as receitas dele usam, lidos do próprio jogo.
local _, ns = ...
local P = {}
ns.Profissoes = P

-- skillLineID -> tipos de material ("classe:subclasse"), usados só até as receitas serem lidas.
-- Os nomes em português vêm do jogo.
local TIPOS = {
  [129] = { ["7:5"] = true },                  -- Primeiros Socorros: tecido
  [164] = { ["7:7"] = true },                  -- Ferraria: metal e pedra
  [165] = { ["7:6"] = true },                  -- Couraria: couro
  [171] = { ["7:9"] = true },                  -- Alquimia: ervas
  [182] = {},                                  -- Herborismo
  [185] = { ["7:8"] = true },                  -- Culinária
  [186] = { ["7:7"] = true },                  -- Mineração (fundição)
  [197] = { ["7:5"] = true },                  -- Alfaiataria: tecido
  [202] = { ["7:7"] = true, ["7:1"] = true },  -- Engenharia
  [333] = { ["7:12"] = true },                 -- Encantamento
  [356] = {},                                  -- Pesca
  [393] = {},                                  -- Esfolamento
}
-- Coleta não tem receitas para ler.
local SO_COLETA = { [182] = true, [356] = true, [393] = true }
-- Subclasse do item "Receita" (classe 9) -> profissão
local RECEITA = { [1] = 165, [2] = 197, [3] = 202, [4] = 164, [5] = 185, [6] = 171, [7] = 129, [8] = 333 }
-- Ferramentas: vender por engano atrapalha o personagem. true = guardar sempre.
local FERRAMENTAS = {
  [2901] = 186, [5956] = 164, [7005] = 393, [6219] = 202, [6256] = 356,
  [6218] = 333, [6339] = 333, [11130] = 333, [11145] = 333, [16207] = 333,
  [5175] = true, [5176] = true, [5177] = true, [5178] = true, -- totens do xamã
}

local cache
function P.Lista()
  if cache then return cache end
  local lista = {}
  for id in pairs(TIPOS) do
    local s = C_SkillInfo.GetSkillLineInfoByID(id)
    if s and s.rank and s.rank > 0 then
      lista[id] = { id = id, nome = s.name, rank = s.rank, max = s.maxRank }
    end
  end
  cache = lista
  return lista
end
ns.Ouvir("SKILL_LINES_CHANGED", function() cache = nil end)
ns.Ouvir("PLAYER_ENTERING_WORLD", function() cache = nil end)

---------------------------------------------------------------- quanto falta para subir
-- Tudo aqui é estimativa: o jogo diz a cor da receita, não a chance exata de ganhar o ponto.
local PONTOS = 25 -- até onde vai a conta; mais longe, as cores mudam demais
local CHANCE = { [0] = 1, [1] = 0.75, [2] = 0.25 } -- laranja, amarela, verde

-- Chance de ganhar ponto fazendo a receita no nível r. lido = nível em que vi a cor.
-- A receita vai perdendo cor até ficar cinza em f.fim.
local function Chance(f, r, lido)
  if not f.fim or f.fim <= lido then return CHANCE[f.cor] end
  local x = (r - lido) / (f.fim - lido)
  if x >= 1 then return 0 end
  if f.cor == 0 then return x < 1 / 3 and 1 or x < 2 / 3 and 0.75 or 0.25 end
  if f.cor == 1 then return x < 0.5 and 0.75 or 0.25 end
  return 0.25
end

-- Quantas vezes fazer a receita para subir. Devolve vezes, até que nível.
local function Vezes(f, prof, lido, meta)
  local vezes, r = 0, prof.rank
  while r < meta do
    local c = Chance(f, r, lido)
    if c <= 0 then break end
    vezes, r = vezes + 1 / c, r + math.max(1, f.pontos or 1)
  end
  return vezes, math.min(r, meta)
end

-- Materiais de uma receita, abrindo os que você mesmo faz (a peça de tecido vem do tecido).
-- caminho evita voltas: há receitas que fazem e desfazem o mesmo material.
local function Somar(t, f, vezes, fazem, caminho)
  for id, qtd in pairs(f.mats) do
    t[id] = (t[id] or 0) + qtd * vezes
    local g = fazem[id]
    if g and g ~= f and not caminho[id] then
      local volta
      for m in pairs(g.mats) do volta = volta or caminho[m] or f.mats[m] end
      caminho[id] = true
      if not volta then Somar(t, g, qtd * vezes / math.max(1, g.rende or 1), fazem, caminho) end
      caminho[id] = nil
    end
  end
end

-- Por profissão: contas[id] = { mats = { [item] = { n, receita, ate } }, planos = { { f, vezes, ate, mats } } }
local contas = {}
local function Conta(prof)
  local lidas = ns.char.receitas[prof.id]
  if not lidas or not lidas.feitas then return nil end
  local c = contas[prof.id]
  if c and c.lidas == lidas and c.rank == prof.rank and c.max == prof.max then return c end
  -- No limite da profissão, conta o que vem depois do treinador.
  local travada = prof.rank >= prof.max
  local meta = travada and prof.rank + PONTOS or math.min(prof.rank + PONTOS, prof.max)
  c = { lidas = lidas, rank = prof.rank, max = prof.max, travada = travada, meta = meta, mats = {}, planos = {} }
  local fazem = {}
  for _, f in ipairs(lidas.feitas) do if f.faz and not fazem[f.faz] then fazem[f.faz] = f end end
  for _, f in ipairs(lidas.feitas) do
    if CHANCE[f.cor] then
      local vezes, ate = Vezes(f, prof, lidas.rank, meta)
      if ate > prof.rank then
        local mats = {}
        Somar(mats, f, vezes, fazem, f.faz and { [f.faz] = true } or {})
        c.planos[#c.planos + 1] = { f = f, vezes = math.ceil(vezes), ate = ate, mats = mats }
        for id, n in pairs(mats) do
          -- Entre as receitas que usam o material, fica a que gasta menos por ponto.
          local por, m = n / (ate - prof.rank), c.mats[id]
          if not m or por < m.por or (por == m.por and ate > m.ate) then
            c.mats[id] = { n = math.ceil(n - 0.001), por = por, receita = f.nome, ate = ate }
          end
        end
      end
    end
  end
  contas[prof.id] = c
  return c
end

-- Quanto guardar do material, somando as suas profissões. Devolve total, partes ou nil.
function P.Precisa(itemID)
  local total, partes = 0, {}
  for _, prof in pairs(P.Lista()) do
    local c = Conta(prof)
    local m = c and c.mats[itemID]
    if m then
      total = total + m.n
      partes[#partes + 1] = { nome = prof.nome, id = prof.id, de = prof.rank, ate = m.ate, n = m.n, receita = m.receita, travada = c.travada and prof.max }
    end
  end
  if #partes == 0 then return nil end
  table.sort(partes, function(a, b) return a.id < b.id end)
  return total, partes
end

-- Receitas que você ainda não tem. A janela da profissão não diz em que ponto elas abrem;
-- quem diz é o treinador, então guardo o que ele mostra quando você passa por lá.
local PERTO = 15 -- pontos que faltam para ainda valer a pena guardar

-- A primeira receita nova que usa o material e ainda daria ponto. Devolve nil se não há nenhuma.
function P.Proxima(itemID)
  local melhor
  for id, prof in pairs(P.Lista()) do
    local lidas, visita = ns.char.receitas[id], ns.char.treinador[id]
    for _, f in ipairs(lidas and lidas.novas or {}) do
      if f.mats[itemID] and not (f.fim and f.fim <= prof.rank) then
        local abre = visita and (visita.abre[f.nome] or f.faz and visita.abre["item:" .. f.faz])
        local x = { receita = f.nome, f = f, abre = abre, prof = prof, visitou = visita ~= nil }
        local m = melhor
        if not m or (abre and not m.abre) or (abre and m.abre and abre - prof.rank < m.abre - m.prof.rank)
          or (not abre and not m.abre and (f.fim or 999) < (m.f.fim or 999)) then melhor = x end
      end
    end
  end
  local x = melhor
  if x and x.abre then
    x.falta = math.max(0, x.abre - x.prof.rank)
    x.perto = x.falta <= PERTO
    local de = math.max(x.abre, x.prof.rank)
    local ate = de < x.prof.max and math.min(de + PONTOS, x.prof.max) or de + PONTOS
    x.n = math.ceil(Vezes({ cor = 0, fim = x.f.fim, pontos = x.f.pontos }, { rank = de }, x.abre, ate) * x.f.mats[itemID] - 0.001)
  end
  return x
end

local function LerTreinador()
  if not IsTradeskillTrainer() then return end
  local ids, novos = {}, {}
  for id, prof in pairs(P.Lista()) do ids[prof.nome] = id end
  for i = 1, GetNumTrainerServices() do
    local nome = GetTrainerServiceInfo(i)
    local pericia, ponto = GetTrainerServiceSkillReq(i)
    local id = pericia and ids[pericia]
    if id and nome and ponto then
      local v = ns.char.treinador[id] or { abre = {} }
      ns.char.treinador[id] = v
      if not v.abre[nome] then novos[id] = (novos[id] or 0) + 1 end
      v.quando, v.abre[nome] = time(), ponto
      local link = GetTrainerServiceItemLink(i)
      local item = link and link:match("item:(%d+)")
      if item then v.abre["item:" .. item] = ponto end
    end
  end
  for id, n in pairs(novos) do
    ns.Diga(("anotei em que ponto abrem %d receitas de %s."):format(n, P.Lista()[id].nome))
  end
end

function P.Frase(partes)
  local t = {}
  for _, p in ipairs(partes) do
    t[#t + 1] = ("subir %s de %d a %d pede cerca de %d, fazendo %s"):format(p.nome, p.de, p.ate, p.n, p.receita)
      .. (p.travada and (" (passar de %d exige o treinador)"):format(p.travada) or "")
  end
  return table.concat(t, "; ")
end

-- Quanto separar: o número fixo que você escolheu, a conta das receitas ou o padrão.
function P.Reserva(uso)
  return ns.db.opcoes.reservaFixa or uso and uso.precisa or ns.db.opcoes.reserva
end

-- A receita mais barata para subir agora, com a lista de materiais.
function P.Plano(prof)
  local c = Conta(prof)
  if not c then return nil end
  local melhor
  for _, p in ipairs(c.planos) do
    local custo, falta, soma = 0, 0, 0
    for id, qtd in pairs(p.f.mats) do
      local preco = ns.Mercado.Preco(id)
      if preco then custo = custo + preco * qtd else falta = falta + 1 end
      soma = soma + qtd
    end
    local pontos = p.ate - prof.rank
    p.falta, p.custo, p.porPonto, p.soma = falta, custo * p.vezes, custo * p.vezes / pontos, soma * p.vezes / pontos
    local m = melhor
    if not m or p.falta < m.falta or (p.falta == m.falta and (p.porPonto < m.porPonto or (p.porPonto == m.porPonto and p.soma < m.soma))) then melhor = p end
  end
  return melhor, c
end

function P.DizerPlano(prof)
  local p, c = P.Plano(prof)
  if not c then return end
  if not p then
    ns.Diga(("%s: nenhuma receita que você sabe dá mais ponto. Veja o treinador."):format(prof.nome))
    return
  end
  local ids, t = {}, {}
  for id in pairs(p.f.mats) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local info = ns.InfoItem(id)
    t[#t + 1] = ("%d %s"):format(p.f.mats[id] * p.vezes, info and info.nome or "item " .. id)
  end
  ns.Diga(("%s de %d a %d: faça cerca de %dx %s. Material: %s%s. É uma média, pela cor das receitas que você sabe."):format(
    prof.nome, prof.rank, p.ate, p.vezes, p.f.nome, table.concat(t, ", "), p.falta == 0 and " (uns " .. ns.Dinheiro(p.custo) .. " no leilão)" or ""))
  if c.travada then ns.Diga(("%s está no limite de %d: antes, fale com o treinador."):format(prof.nome, prof.max)) end
end

local FORCA = { cinza = 1, depois = 2, agora = 3 }

-- Lê as receitas da janela de profissão aberta e guarda que materiais elas usam:
-- agora = receita aprendida que ainda dá ponto; depois = ainda não aprendida; cinza = não dá mais ponto.
local function LerReceitas()
  local T = C_TradeSkillUI
  if (T.IsTradeSkillLinked and T.IsTradeSkillLinked()) or (T.IsTradeSkillGuild and T.IsTradeSkillGuild())
    or (T.IsNPCCrafting and T.IsNPCCrafting()) then return end
  local base = T.GetBaseProfessionInfo()
  local prof = base and P.Lista()[base.professionID]
  if not prof then return end

  local mats, receitas, achou, feitas, novas = {}, 0, false, {}, {}
  for _, receitaID in ipairs(T.GetAllRecipeIDs() or {}) do
    local feito = T.GetRecipeItemLink and T.GetRecipeItemLink(receitaID)
    feito = feito and tonumber(feito:match("item:(%d+)"))
    local r = T.GetRecipeInfo(receitaID)
    local esquema = r and T.GetRecipeSchematic(receitaID, false)
    if esquema then
      receitas = receitas + 1
      local estado = "depois"
      if r.learned then
        estado = r.relativeDifficulty == Enum.TradeskillRelativeDifficulty.Trivial and "cinza" or "agora"
      end
      local f = { nome = r.name or "receita " .. receitaID, cor = r.relativeDifficulty or 3, pontos = r.numSkillUps, mats = {},
        fim = r.maxTrivialLevel and r.maxTrivialLevel > 0 and r.maxTrivialLevel or nil, faz = esquema.outputItemID or feito, rende = esquema.quantityMin }
      local lista = r.learned and feitas or novas
      lista[#lista + 1] = f
      for _, vaga in ipairs(esquema.reagentSlotSchematics or {}) do
        local primeiro = vaga.reagents and vaga.reagents[1] and vaga.reagents[1].itemID
        if primeiro and primeiro > 0 and vaga.required ~= false then f.mats[primeiro] = (f.mats[primeiro] or 0) + math.max(1, vaga.quantityRequired or 1) end
        for _, reagente in ipairs(vaga.reagents or {}) do
          local id = reagente.itemID
          if id and id > 0 then
            achou = true
            if not mats[id] or FORCA[estado] > FORCA[mats[id]] then mats[id] = estado end
          end
        end
      end
    end
  end
  if not achou then return end
  local antes = ns.char.receitas[prof.id]
  ns.char.receitas[prof.id] = { quando = time(), rank = prof.rank, mats = mats, feitas = feitas, novas = novas }
  if not antes then
    ns.Diga(("li %d receitas de %s. O veredito já usa essas receitas."):format(receitas, prof.nome))
  end
  -- Diz a conta na primeira leitura e a cada nível novo.
  if not antes or not antes.feitas or antes.rank ~= prof.rank then P.DizerPlano(prof) end
  ns.Log(("receitas %d: %d"):format(prof.id, receitas))
end

-- A lista muda várias vezes seguidas ao abrir a janela; lê uma vez só, depois que assenta.
local marcada
local function Agendar()
  if marcada then return end
  marcada = true
  C_Timer.After(1, function()
    marcada = nil
    LerReceitas()
  end)
end
ns.Ouvir("TRADE_SKILL_SHOW", Agendar)
ns.Ouvir("TRADE_SKILL_LIST_UPDATE", Agendar)

local lendo
local function AgendarTreinador()
  if lendo then return end
  lendo = true
  C_Timer.After(0.5, function()
    lendo = nil
    LerTreinador()
  end)
end
ns.Ouvir("TRAINER_SHOW", AgendarTreinador)
ns.Ouvir("TRAINER_UPDATE", AgendarTreinador)
ns.Ouvir("TRAINER_SERVICE_INFO_NAME_UPDATE", AgendarTreinador)

-- Como o personagem usa o item. Devolve { estado, nome da profissão } ou nil.
-- Estados: ferramenta, receita, agora, talvez, depois, cinza (do mais forte para o mais fraco).
local ORDEM = { cinza = 1, depois = 2, talvez = 3, agora = 4 }
-- Ferramenta de trabalho, tenha você a profissão ou não.
function P.Ferramenta(itemID) return FERRAMENTAS[itemID] ~= nil end

function P.Uso(itemID, info)
  local minhas = P.Lista()
  local f = FERRAMENTAS[itemID]
  if f == true then return { estado = "ferramenta" } end
  if f and minhas[f] then return { estado = "ferramenta", nome = minhas[f].nome } end
  if info.classe == 9 then
    local p = minhas[RECEITA[info.sub] or 0]
    return p and { estado = "receita", nome = p.nome } or nil
  end
  local melhor
  for id, prof in pairs(minhas) do
    local lidas, estado = ns.char.receitas[id], nil
    if lidas then
      estado = lidas.mats[itemID]
    elseif TIPOS[id][info.classe .. ":" .. info.sub] then
      estado = "talvez"
    end
    if estado and (not melhor or ORDEM[estado] > ORDEM[melhor.estado]
        or (estado == melhor.estado and id < melhor.id)) then
      melhor = { estado = estado, nome = prof.nome, id = id }
    end
  end
  local precisa, partes = P.Precisa(itemID)
  if precisa then
    melhor = melhor or {}
    melhor.estado, melhor.nome, melhor.id, melhor.precisa, melhor.partes = "agora", partes[1].nome, partes[1].id, precisa, partes
  elseif melhor and melhor.estado == "depois" then
    melhor.proxima = P.Proxima(itemID)
    if melhor.proxima then
      melhor.nome, melhor.id = melhor.proxima.prof.nome, melhor.proxima.prof.id
    elseif ns.char.receitas[melhor.id].novas then
      melhor.estado = "cinza"
    end
  end
  return melhor
end

function P.FaltaLer()
  local t = {}
  for id, prof in pairs(P.Lista()) do
    if not SO_COLETA[id] and not (ns.char.receitas[id] and ns.char.receitas[id].novas) then t[#t + 1] = prof.nome end
  end
  table.sort(t)
  return t
end

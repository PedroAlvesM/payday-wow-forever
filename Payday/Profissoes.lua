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

  local mats, receitas, achou = {}, 0, false
  for _, receitaID in ipairs(T.GetAllRecipeIDs() or {}) do
    local r = T.GetRecipeInfo(receitaID)
    local esquema = r and T.GetRecipeSchematic(receitaID, false)
    if esquema then
      receitas = receitas + 1
      local estado = "depois"
      if r.learned then
        estado = r.relativeDifficulty == Enum.TradeskillRelativeDifficulty.Trivial and "cinza" or "agora"
      end
      for _, vaga in ipairs(esquema.reagentSlotSchematics or {}) do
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
  ns.char.receitas[prof.id] = { quando = time(), rank = prof.rank, mats = mats }
  if not antes then
    ns.Diga(("li %d receitas de %s. O veredito já usa essas receitas."):format(receitas, prof.nome))
  end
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

-- Como o personagem usa o item. Devolve { estado, nome da profissão } ou nil.
-- Estados: ferramenta, receita, agora, talvez, depois, cinza (do mais forte para o mais fraco).
local ORDEM = { cinza = 1, depois = 2, talvez = 3, agora = 4 }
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
  return melhor
end

function P.FaltaLer()
  local t = {}
  for id, prof in pairs(P.Lista()) do
    if not SO_COLETA[id] and not ns.char.receitas[id] then t[#t + 1] = prof.nome end
  end
  table.sort(t)
  return t
end

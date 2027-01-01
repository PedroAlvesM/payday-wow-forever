-- Compara equipamento com o que o personagem está usando.
-- Os pesos são aproximações próprias para quem está subindo de nível, não uma simulação.
-- Unidade: 1 ponto = 1 de poder de ataque (físicos) ou 1 de poder mágico (conjuradores).
local _, ns = ...
local E = {}
ns.Equipamento = E

---------------------------------------------------------------- pesos
-- Regra clássica: 14 de poder de ataque = 1 de dano por segundo; Força dá 2 de poder a várias classes.
local function Fisico(forca, agi, extra)
  local p = { forca = forca, agi = agi, int = 0.1, esp = 0.1, vig = 0.5, pa = 1, pm = 0.2, crit = 10, acerto = 10,
    pressa = 7, mana5 = 0.3, dps = 12, dpsLonge = 1, armadura = 0.02, defesa = 0.3 }
  for k, v in pairs(extra or {}) do p[k] = v end
  return p
end
local function Magia(extra)
  local p = { forca = 0, agi = 0.05, int = 0.6, esp = 0.4, vig = 0.4, pa = 0, pm = 1, crit = 8, acerto = 8,
    pressa = 6, mana5 = 1.5, dps = 0.3, dpsLonge = 1.5, armadura = 0.01, defesa = 0.1 }
  for k, v in pairs(extra or {}) do p[k] = v end
  return p
end
local CURA = { int = 1, esp = 0.7, mana5 = 2, acerto = 0, cura = 1 }
local TANQUE = { vig = 1.5, armadura = 0.08, defesa = 1.5, dps = 6, bloqueio = 0.5 }
local CACADOR = { pm = 0, int = 0.3, dps = 1, dpsLonge = 12, paLonge = 1 }

-- Corpo a corpo de quem está subindo de nível: Força e Agilidade saem das contas do próprio jogo (ver Vivos).
local VIVO = { vivo = true }

-- Por classe: as três árvores, na ordem do jogo, e a que vale antes de gastar pontos.
local CLASSES = {
  WARRIOR = { Fisico(2, 0.4, VIVO), Fisico(2, 0.4, VIVO), Fisico(1.5, 1, TANQUE), padrao = 1 },
  PALADIN = { Magia(CURA), Fisico(1.5, 0.7, TANQUE), Fisico(2, 0.4, { int = 0.3, vivo = true }), padrao = 3 },
  HUNTER = { Fisico(0.3, 2, CACADOR), Fisico(0.3, 2, CACADOR), Fisico(0.5, 2, CACADOR), padrao = 1 },
  ROGUE = { Fisico(1, 1.5, VIVO), Fisico(1, 1.5, VIVO), Fisico(1, 1.5, VIVO), padrao = 2 },
  PRIEST = { Magia(CURA), Magia(CURA), Magia(), padrao = 3 },
  SHAMAN = { Magia(), Fisico(2, 0.4, { int = 0.5, pm = 0.4, vivo = true, xama = true }), Magia(CURA), padrao = 2 },
  MAGE = { Magia(), Magia(), Magia(), padrao = 3 },
  WARLOCK = { Magia({ vig = 0.7 }), Magia({ vig = 0.8 }), Magia({ vig = 0.6 }), padrao = 1 },
  -- Druida em forma animal não usa o dano da arma.
  DRUID = { Magia(), Fisico(2, 1.6, { dps = 1 }), Magia(CURA), padrao = 2 },
}

-- Nome do atributo no jogo -> peso
local ATRIBUTO = {
  ITEM_MOD_STRENGTH_SHORT = "forca", ITEM_MOD_AGILITY_SHORT = "agi", ITEM_MOD_INTELLECT_SHORT = "int",
  ITEM_MOD_SPIRIT_SHORT = "esp", ITEM_MOD_STAMINA_SHORT = "vig",
  ITEM_MOD_ATTACK_POWER_SHORT = "pa", ITEM_MOD_MELEE_ATTACK_POWER_SHORT = "pa", ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "paLonge",
  ITEM_MOD_SPELL_POWER_SHORT = "pm", ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "pm", ITEM_MOD_SPELL_HEALING_DONE_SHORT = "cura",
  ITEM_MOD_CRIT_RATING_SHORT = "crit", ITEM_MOD_HIT_RATING_SHORT = "acerto", ITEM_MOD_HASTE_RATING_SHORT = "pressa",
  ITEM_MOD_MANA_REGENERATION_SHORT = "mana5", ITEM_MOD_POWER_REGEN0_SHORT = "mana5",
  ITEM_MOD_DODGE_RATING_SHORT = "defesa", ITEM_MOD_PARRY_RATING_SHORT = "defesa", ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "defesa",
  ITEM_MOD_BLOCK_VALUE_SHORT = "bloqueio", ITEM_MOD_EXTRA_ARMOR_SHORT = "armadura", RESISTANCE0_NAME = "armadura",
}
local DPS = "ITEM_MOD_DAMAGE_PER_SECOND_SHORT"

---------------------------------------------------------------- classe e árvore
local arvore -- { n, nome, pontos }
-- Talentos do xamã que fazem o Intelecto valer no corpo a corpo: feitiço, pontos e quanto dá por ponto de Intelecto.
-- Destreza Mental: até 100% do Intelecto em poder de ataque. Rapidez Mental: até 30% em dano de feitiços.
local TALENTOS = { { id = 415140, max = 3, peso = "pa", total = 1 }, { id = 30812, max = 2, peso = "pm", total = 0.3 } }
local lidos -- por talento, os pontos gastos; false = não deu para ler

local function Config()
  local grupo = C_SpecializationInfo.GetActiveSpecGroup()
  local config = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(grupo)
  local dados = config and C_Traits.GetConfigInfo(config)
  local id = dados and dados.treeIDs and dados.treeIDs[1]
  return id and config, id
end
local function LerTalentos()
  local config, id = Config()
  if not config then return nil end
  local r = {}
  for _, no in ipairs(C_Traits.GetTreeNodes(id)) do
    local info = C_Traits.GetNodeInfo(config, no)
    for _, entrada in ipairs(info and info.entryIDs or {}) do
      local e = C_Traits.GetEntryInfo(config, entrada)
      local d = e and e.definitionID and C_Traits.GetDefinitionInfo(e.definitionID)
      for i, t in ipairs(TALENTOS) do
        if d and d.spellID == t.id then r[i] = math.min(info.activeRank, t.max) end
      end
    end
  end
  return r[1] and r[2] and r or nil
end
local function Talentos()
  if lidos == nil then
    local ok, r = pcall(LerTalentos)
    lidos = ok and r or false
  end
  return lidos
end
local function LerArvore()
  local config, id = Config()
  if not config then return nil end
  local grupos, ids = C_Traits.GetGroupDisplayInfoByTreeID(id), {}
  table.sort(grupos, function(a, b) return a.orderIndex < b.orderIndex end)
  for i, g in ipairs(grupos) do ids[i] = g.groupID end
  local gasto = {}
  for _, g in ipairs(C_Traits.GetGroupCurrencyInfo(config, ids)) do
    gasto[g.traitNodeGroupID] = g.currencyInfos[1] and g.currencyInfos[1].spent or 0
  end
  local melhor
  for i, g in ipairs(grupos) do
    local n = gasto[g.groupID] or 0
    if n > 0 and (not melhor or n > melhor.pontos) then melhor = { n = i, nome = g.displayName, pontos = n } end
  end
  return melhor
end

-- Quanto 1 ponto de Força e de Agilidade dá a este personagem, em poder de ataque.
-- O jogo informa o poder de ataque e a chance de crítico; 1% de crítico vale 1% do dano que ele causa hoje.
local FORCA, AGILIDADE = 1, 2
local ultimos -- a última leitura boa, para quando o jogo não deixar ler
local function Vivos()
  local function PorPonto(f, qual)
    local _, tem = UnitStat("player", qual)
    return (f(qual, tem + 20) - f(qual, tem)) / 20
  end
  local menor, maior = UnitDamage("player")
  local porCritico = (menor + maior) / 2 / UnitAttackSpeed("player") * 14 / 100
  local v = { forca = PorPonto(GetAttackPowerForStat, FORCA),
    agi = PorPonto(GetAttackPowerForStat, AGILIDADE) + PorPonto(GetCritChanceFromStat, AGILIDADE) * 100 * porCritico }
  assert(v.forca > 0 and v.forca < 10 and v.agi >= 0 and v.agi < 10)
  return v
end
local function ComVivos(p)
  if not p.vivo then return p end
  local ok, v = pcall(Vivos)
  if ok then ultimos = v end
  local n = {}
  for k, x in pairs(p) do n[k] = x end
  -- Cada ponto de Agilidade também dá 2 de armadura.
  if ultimos then n.forca, n.agi = ultimos.forca, ultimos.agi + 2 * p.armadura end
  local talentos = p.xama and Talentos()
  for i, t in ipairs(talentos and TALENTOS or {}) do n.int = n.int + talentos[i] / t.max * t.total * p[t.peso] end
  return n
end

-- Devolve pesos, número da árvore, nome (se lido do jogo), e como foi escolhida.
function E.Perfil()
  local _, classe = UnitClass("player")
  local c = CLASSES[classe]
  if not c then return nil end
  local fixa = ns.char.arvore
  if fixa and c[fixa] then return ComVivos(c[fixa]), fixa, nil, "escolhida por você" end
  if arvore == nil then
    local ok, lida = pcall(LerArvore)
    arvore = ok and lida or false
  end
  if arvore and c[arvore.n] then return ComVivos(c[arvore.n]), arvore.n, arvore.nome, "pelos seus talentos" end
  return ComVivos(c[c.padrao]), c.padrao, nil, "padrão da classe"
end
for _, evento in ipairs({ "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED", "ACTIVE_COMBAT_CONFIG_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP" }) do
  ns.Ouvir(evento, function() arvore, lidos = nil, nil end)
end

---------------------------------------------------------------- pontos
local LONGE = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }

-- Devolve pontos e os atributos lidos. nil = o jogo ainda não carregou o item.
function E.Pontos(link, equipLoc, pesos, secundaria)
  local st = C_Item.GetItemStats(link)
  if not st then return nil end
  local soma = 0
  for nome, valor in pairs(st) do
    if type(valor) == "number" then
      local peso = nome == DPS and (LONGE[equipLoc] and "dpsLonge" or "dps") or ATRIBUTO[nome]
      -- A arma da mão secundária causa metade do dano.
      soma = soma + valor * (peso and pesos[peso] or 0) * (nome == DPS and secundaria and 0.5 or 1)
    end
  end
  return soma, st
end

local ESPACOS = {
  INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
  INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
  INVTYPE_FINGER = { 11, 12 }, INVTYPE_CLOAK = { 15 },
  INVTYPE_WEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16 },
  INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
  INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
  -- Berloque e relíquia ficam de fora: o valor deles está no efeito, que não dá para pontuar.
}
E.ESPACOS = ESPACOS

-- Pontos do que está no espaço. Devolve pontos, link, tipo. Vazio = 0. Ainda carregando = nil.
local function Usado(espaco, pesos)
  local link = GetInventoryItemLink("player", espaco)
  if not link then
    if GetInventoryItemID("player", espaco) then return nil end
    return 0
  end
  local info = ns.InfoItem(link)
  if not info then return nil end
  local p = E.Pontos(link, info.equipLoc, pesos, espaco == 17)
  return p, link, info.equipLoc
end

-- O personagem pode usar agora? Nível e tipo de arma ou armadura.
function E.PodeUsar(itemID, info)
  if info.nivelMin > UnitLevel("player") then return false end
  if C_PlayerInfo and C_PlayerInfo.CanUseItem then return C_PlayerInfo.CanUseItem(itemID) and true or false end
  return true
end

-- Quanto o item é melhor que o equipado.
-- Devolve { ganho, pct (nil se o espaço está vazio), link do atual, espaco } ou nil se não é melhor.
function E.Comparar(itemID, link, info)
  local espacos = info.equipLoc and ESPACOS[info.equipLoc]
  if not espacos or not E.PodeUsar(itemID, info) then return nil end
  local pesos = E.Perfil()
  if not pesos then return nil end
  local novo = E.Pontos(link, info.equipLoc, pesos, espacos[1] == 17)
  if not novo or novo <= 0 then return nil end

  local atual, atualLink, espaco
  if espacos[1] == 16 or espacos[1] == 17 then
    local p16, l16, t16 = Usado(16, pesos)
    local p17, l17, t17 = Usado(17, pesos)
    if not p16 or not p17 then return nil end
    if info.equipLoc == "INVTYPE_2HWEAPON" then
      -- Arma de duas mãos troca as duas: precisa ganhar da soma.
      atual, atualLink, espaco = p16 + p17, l16 or l17, 16
    elseif espacos[1] == 16 then
      atual, atualLink, espaco = p16, l16, 16
      -- Quem já usa duas armas pode trocar a mais fraca.
      if info.equipLoc == "INVTYPE_WEAPON" and (t17 == "INVTYPE_WEAPON" or t17 == "INVTYPE_WEAPONOFFHAND") and novo <= p16 then
        novo = E.Pontos(link, info.equipLoc, pesos, true)
        atual, atualLink, espaco = p17, l17, 17
      end
    else
      -- Mão secundária só conta se a principal não ocupa as duas.
      if t16 == "INVTYPE_2HWEAPON" then return nil end
      atual, atualLink, espaco = p17, l17, 17
    end
  else
    for _, s in ipairs(espacos) do
      local p, l = Usado(s, pesos)
      if not p then return nil end
      if not atual or p < atual then atual, atualLink, espaco = p, l, s end
    end
  end

  local ganho = novo - atual
  -- Diferença pequena não conta: os pesos não têm essa precisão.
  if ganho < 1 or ganho < atual * 0.05 then return nil end
  return { ganho = ganho, pct = atual > 0 and math.floor(ganho / atual * 100 + 0.5) or nil, link = atualLink, espaco = espaco }
end

-- Para quem a comparação foi feita, e de onde saiu a árvore.
function E.Para()
  local pesos, qual, nome, como = E.Perfil()
  if not pesos then return "" end
  if como == "padrão da classe" then
    return ("Não achei pontos de talento: comparei pela árvore %d, que é um palpite. Para mudar: /payday arvore 1, 2 ou 3."):format(qual)
  end
  local t = ("Comparei para %s, %s."):format(nome or "a árvore " .. qual, como)
  if not pesos.xama then return t end
  local talentos, destreza = Talentos(), C_Spell.GetSpellName(TALENTOS[1].id) or "Mental Dexterity"
  if not talentos then return t .. (" Não consegui ler o talento %s: o Intelecto pode valer mais do que contei."):format(destreza) end
  return t .. (" %s: %d de %d, então cada ponto de Intelecto dá %s de poder de ataque."):format(destreza, talentos[1], TALENTOS[1].max,
    (("%.2f"):format(talentos[1] / TALENTOS[1].max):gsub("%.", ",")))
end

-- A conta de um item, atributo por atributo: "Vigor 4 x 0.5 = 2.0".
function E.Conta(link, equipLoc, pesos)
  local soma, st = E.Pontos(link, equipLoc, pesos)
  if not soma then return nil end
  local t = {}
  for nome, valor in pairs(st) do
    if type(valor) == "number" then
      local peso = nome == DPS and (LONGE[equipLoc] and "dpsLonge" or "dps") or ATRIBUTO[nome]
      local p = peso and pesos[peso] or 0
      t[#t + 1] = ("%s %s x %.2f = %.1f"):format(_G[nome] or nome, math.floor(valor * 10 + 0.5) / 10, p, valor * p)
    end
  end
  table.sort(t)
  return ("%s: %.1f pontos (%s)."):format(link, soma, #t > 0 and table.concat(t, ", ") or "nada lido")
end

function E.Frase(m)
  if not m.link then return "Você não tem nada nesse espaço." end
  if not m.pct or m.pct > 200 then return "Muito melhor que " .. m.link .. "." end
  return ("Cerca de %d%% melhor que %s."):format(m.pct, m.link)
end

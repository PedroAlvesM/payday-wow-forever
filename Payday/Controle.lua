-- Controle: enquanto o painel está aberto, os botões do controle são dele.
--
-- Regra importante: nunca escrever no sistema de controle da Blizzard (GamepadMode, SmartNavigation).
-- Isso trava o jogo. Aqui só usamos atalhos temporários de um quadro nosso, que têm prioridade
-- e somem quando o painel fecha. O aperto continua valendo como ação do jogador, exigida para anunciar.
local _, ns = ...
local C = {}
ns.Controle = C

local dono = CreateFrame("Frame")
local estado = "solto" -- solto | painel | leilao

local PAINEL = {
  { "PADDUP", "Cima", function() ns.Painel.Mover(-1) end },
  { "PADDDOWN", "Baixo", function() ns.Painel.Mover(1) end },
  { "PADDLEFT", "Esquerda", function() ns.Painel.Preco(-1) end },
  { "PADDRIGHT", "Direita", function() ns.Painel.Preco(1) end },
  { "PAD1", "A", function() ns.Painel.Confirmar() end },
  { "PAD2", "B", function() ns.Painel.Fechar() end },
  { "PAD3", "X", function() ns.Painel.Escanear() end },
  { "PAD4", "Y", function() ns.Painel.Duracao() end },
  { "PADLSHOULDER", "LB", function() ns.Painel.Quantidade(-1) end },
  { "PADRSHOULDER", "RB", function() ns.Painel.Quantidade(1) end },
  { "PADLSTICK", "L3", function() ns.Painel.Alternar() end },
  { "PADRSTICK", "R3", function() ns.Painel.Aba(1) end }, -- reserva do RT,
  { "PADRTRIGGER", "RT", function() ns.Painel.Aba(1) end },
  { "PADLTRIGGER", "LT", function() ns.Painel.Aba(-1) end },
}
for _, t in ipairs(PAINEL) do
  local b = CreateFrame("Button", "PaydayControle" .. t[2], dono)
  b:RegisterForClicks("AnyDown")
  b:SetScript("OnClick", t[3])
end

local function Desejado()
  if not ns.ModoControle() then return "solto" end
  if ns.Painel.quadro:IsShown() then return "painel" end
  if ns.Mercado.aberto then return "leilao" end
  return "solto"
end

local function Aplicar()
  -- Em combate o jogo não deixa mexer em atalhos; PLAYER_REGEN_ENABLED chama de novo.
  if InCombatLockdown() then return end
  local novo = Desejado()
  if novo == estado then return end
  ClearOverrideBindings(dono)
  estado = novo
  if novo == "solto" then return end
  for _, t in ipairs(PAINEL) do
    -- Com o painel fechado no leilão, só o L3 fica nosso, para reabrir.
    if novo == "painel" or t[2] == "L3" then
      SetOverrideBindingClick(dono, true, t[1], "PaydayControle" .. t[2])
    end
  end
end

-- Um quadro depois: a Blizzard arma os atalhos dela ao abrir a janela, e os nossos vêm por último.
function C.Atualizar() C_Timer.After(0, Aplicar) end

function C.Estado() return estado end

ns.Ouvir("PLAYER_REGEN_DISABLED", function()
  -- Começou uma luta: fecha o painel e devolve os botões enquanto ainda é permitido.
  if not InCombatLockdown() then
    ClearOverrideBindings(dono)
    estado = "solto"
  end
  ns.Painel.quadro:Hide()
end)
ns.Ouvir("PLAYER_REGEN_ENABLED", function() C.Atualizar() end)

---------------------------------------------------------------- dicas na tela
local LETRA = { PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y", PADLSHOULDER = "LB", PADRSHOULDER = "RB", PADLSTICK = "L3", PADRTRIGGER = "RT", PADLTRIGGER = "LT",
  PADDLEFT = "Esq", PADDRIGHT = "Dir" }
local function Icone(tecla)
  local u = InputIconTextureSetUtility
  if u and u.GetNormalActiveInputIconButtonTexture then
    local ok, atlas = pcall(u.GetNormalActiveInputIconButtonTexture, tecla)
    if ok and type(atlas) == "string" and atlas ~= "" then return "|A:" .. atlas .. ":28:28|a" end
  end
  return "|cffe5be5b" .. LETRA[tecla] .. "|r"
end

function C.DicasDasAbas() return Icone("PADLTRIGGER"), Icone("PADRTRIGGER") end

local CONFIRMA = { vender = "anunciar", anuncios = "retirar", ofertas = "comprar", achados = "favoritar" }
local ESCANEIA = { inicio = "escanear", vender = "escanear", anuncios = "conferir de novo", giro = "escanear", fazer = "escanear", guia = "escanear", ofertas = "escanear", achados = "procurar de novo" }

-- Duas linhas, só com o que vale agora. s = { modo, leilao, item, varios, armado }
function C.Dicas(s)
  local um, dois = {}, {}
  local function Por(t, texto, ...)
    local icones = ""
    for _, tecla in ipairs({ ... }) do icones = icones .. (icones ~= "" and " " or "") .. Icone(tecla) end
    t[#t + 1] = icones .. " " .. texto
  end
  if s.armado then
    Por(um, "confirmar", "PAD1")
    Por(um, "cancelar", "PAD2")
    return table.concat(um, "    "), ""
  end
  if s.leilao then
    if s.item and CONFIRMA[s.modo] then Por(um, CONFIRMA[s.modo], "PAD1") end
    Por(um, ESCANEIA[s.modo], "PAD3")
    if s.item and s.modo == "vender" then
      Por(um, "duração", "PAD4")
      Por(dois, "preço", "PADDLEFT", "PADDRIGHT")
    end
    if s.modo == "ofertas" then Por(dois, ns.db.opcoes.mostrarNpc and "esconder itens de NPCs" or "mostrar itens de NPCs", "PAD4") end
    if s.varios and (s.modo == "vender" or s.modo == "ofertas") then Por(dois, "quantidade", "PADLSHOULDER", "PADRSHOULDER") end
  end
  if s.modo == "giro" then
    Por(dois, ns.Vendas.minhas and "ver mercado" or "ver suas vendas", "PAD4")
    Por(dois, "mudar a ordem", "PADRSHOULDER")
  end
  Por(um, "fechar", "PAD2")
  if s.leilao and s.modo ~= "giro" then Por(dois, "abre e fecha", "PADLSTICK") end
  return table.concat(um, "    "), table.concat(dois, "    ")
end

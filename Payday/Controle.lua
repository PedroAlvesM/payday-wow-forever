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
  { "PADRSTICK", "R3", function() ns.Painel.TrocarModo("achados") end },
  { "PADRTRIGGER", "RT", function() ns.Painel.TrocarModo("ofertas") end },
  { "PADLTRIGGER", "LT", function() ns.Painel.TrocarModo("giro") end },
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
local LETRA = { PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y", PADLSHOULDER = "LB", PADRSHOULDER = "RB", PADLSTICK = "L3", PADRSTICK = "R3", PADRTRIGGER = "RT", PADLTRIGGER = "LT" }
local function Icone(tecla)
  local u = InputIconTextureSetUtility
  if u and u.GetNormalActiveInputIconButtonTexture then
    local ok, atlas = pcall(u.GetNormalActiveInputIconButtonTexture, tecla)
    if ok and type(atlas) == "string" and atlas ~= "" then return "|A:" .. atlas .. ":18:18|a" end
  end
  return "|cffe5be5b" .. LETRA[tecla] .. "|r"
end

function C.Dicas(noLeilao, modo)
  if modo == "giro" then
    return table.concat({ Icone("PAD4") .. (ns.Vendas.minhas and " mercado" or " suas vendas"), Icone("PADRSHOULDER") .. " mudar a ordem",
      Icone("PADLTRIGGER") .. " voltar", Icone("PAD2") .. " fechar" }, "   ") .. (noLeilao and "   " .. Icone("PAD3") .. " escanear" or "")
  end
  if not noLeilao then return "Direcional: escolher    " .. Icone("PAD2") .. " fechar" end
  if modo == "achados" then
    return table.concat({ Icone("PAD1") .. " favoritar", Icone("PAD3") .. " procurar de novo", Icone("PADRSTICK") .. " voltar às vendas",
      Icone("PAD2") .. " fechar" }, "   ") .. "\nDirecional: cima/baixo escolhe"
  end
  if modo == "ofertas" then
    return table.concat({ Icone("PAD1") .. " comprar", Icone("PAD3") .. " escanear", Icone("PADLSHOULDER") .. Icone("PADRSHOULDER") .. " quantidade",
      Icone("PADRTRIGGER") .. " voltar às vendas", Icone("PAD2") .. " cancelar" }, "   ") .. "\nDirecional: cima/baixo escolhe"
  end
  return table.concat({
    Icone("PAD1") .. " anunciar", Icone("PAD3") .. " escanear", Icone("PAD4") .. " duração",
    Icone("PADLSHOULDER") .. Icone("PADRSHOULDER") .. " quantidade",
    Icone("PAD2") .. " voltar", Icone("PADLSTICK") .. " abre/fecha",
  }, "   ") .. "\nDirecional: cima/baixo escolhe, esquerda/direita muda o preço   " .. Icone("PADRSTICK") .. " achados   " .. Icone("PADRTRIGGER") .. " compras   " .. Icone("PADLTRIGGER") .. " vendidos"
end

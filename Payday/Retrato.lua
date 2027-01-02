-- Retrato: o que o Payday acha da bolsa, do banco, dos anúncios e do que vale ficar de olho, salvo
-- junto com os outros dados. É só para ler fora do jogo, com as mesmas regras da tela.
-- O jogo grava o arquivo ao sair ou no /reload.
local _, ns = ...
local R = {}
ns.Retrato = R

local ESPERA = 5 -- a bolsa muda várias vezes seguidas: junto tudo numa conta só

local function Bolsa()
  local t, cheia = {}, false
  local function Por(g, v)
    t[#t + 1] = { itemID = g.itemID, nome = g.info.nome, qtd = g.total, codigo = v.codigo, anunciar = v.anunciar, motivo = v.motivo,
      leilao = v.leilao, vendedor = g.info.vendedor, pago = ns.Compras.Media(g.itemID), preso = g.vinculado or nil, banco = g.banco }
  end
  for _, g in ipairs((ns.LerBolsa())) do
    cheia = true
    if ns.Veredito.Vendavel(g.itemID, g.info, g.vinculado) then Por(g, ns.Veredito.Avaliar(g.itemID, g.info, g.vinculado, g.total)) end
  end
  for _, g in ipairs(ns.Banco.Lista()) do Por(g, g.veredito) end
  return t, cheia
end

local function Anuncios()
  local t = {}
  for _, a in ipairs(ns.Anuncios.Montar()) do
    t[#t + 1] = { itemID = a.itemID, nome = a.info.nome, qtd = a.total, preco = a.preco, codigo = a.r.codigo, texto = a.r.texto, fim = a.x.fim }
  end
  return t
end

local function Olho()
  local t = {}
  for _, x in ipairs(ns.Guia.Lista()) do
    t[#t + 1] = { itemID = x.itemID, nome = x.info.nome, codigo = x.codigo, preco = x.preco, ate = x.ate, alvo = x.alvo, qtd = x.qtd,
      dia = x.guia.dia, taxa = x.guia.taxa }
  end
  return t
end

-- saindo: na saída o jogo pode já ter esvaziado a bolsa; aí fica valendo o retrato anterior.
function R.Tirar(saindo)
  if not ns.char then return end
  for id in pairs(ns.char.compras) do ns.InfoItem(id) end -- guarda o nome do que foi comprado
  local itens, cheia = Bolsa()
  if saindo and not cheia then return end
  local antes = ns.char.retrato
  ns.char.retrato = { quando = time(), versao = ns.VERSAO, ouro = GetMoney(), nivel = UnitLevel("player"), itens = itens, anuncios = Anuncios(),
    -- A lista de olho passa por milhares de itens: na saída, a última serve.
    olho = saindo and antes and antes.olho or Olho(), olhoQuando = saindo and antes and antes.olhoQuando or time() }
end

local marcado
local function Marcar()
  if marcado then return end
  marcado = true
  C_Timer.After(ESPERA, function()
    if InCombatLockdown() then marcado = nil return end -- a próxima mudança ou a saída refaz
    marcado = nil
    R.Tirar()
  end)
end
for _, evento in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "AUCTION_HOUSE_CLOSED", "MAIL_INBOX_UPDATE", "BANKFRAME_CLOSED" }) do
  ns.Ouvir(evento, Marcar)
end
-- Um erro aqui não pode impedir o jogo de gravar o resto.
ns.Ouvir("PLAYER_LOGOUT", function() pcall(R.Tirar, true) end)

-- Acrescenta as linhas do Payday na caixinha (tooltip) do item.
-- No modo de controle, selecionar o item na bolsa abre a mesma caixinha.
local _, ns = ...

local function Secreto(v) return issecretvalue and issecretvalue(v) end

local function DadosDaBolsa(tooltip)
  local info = tooltip.info or tooltip.processingInfo
  if info and info.getterName == "GetBagItem" and info.getterArgs then
    return C_Container.GetContainerItemInfo(info.getterArgs[1], info.getterArgs[2])
  end
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
  if (tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip) or not ns.db then return end
  local id = data and data.id
  if not id or Secreto(id) then return end
  local espaco = DadosDaBolsa(tooltip)
  local info = ns.InfoItem(espaco and espaco.hyperlink or id)
  if not info or ns.LixoIgnorado(id, info.qualidade) then return end

  local vinculado = espaco and espaco.isBound or false
  ns.ultimo = { itemID = id, info = info, vinculado = vinculado }
  local tenho = C_Item.GetItemCount(id) or 0
  local r = ns.Veredito.Avaliar(id, info, vinculado, tenho)
  local rotulo = ns.Veredito.ROTULO[r.codigo]
  local pilha = espaco and espaco.stackCount or 1

  local function Valor(v)
    if pilha > 1 then return ns.Dinheiro(v) .. "  (" .. pilha .. "x = " .. ns.Dinheiro(v * pilha) .. ")" end
    return ns.Dinheiro(v)
  end
  tooltip:AddLine(" ")
  tooltip:AddDoubleLine("Leilão", r.leilao and Valor(r.leilao) or "sem preço", 0.9, 0.75, 0.36, 1, 1, 1)
  tooltip:AddDoubleLine("Vendedor", r.vendedor > 0 and Valor(r.vendedor) or "não compra", 0.9, 0.75, 0.36, 1, 1, 1)
  if r.leilao then
    local sumiu, horas = ns.Vendas.Sumiu(id)
    tooltip:AddDoubleLine("Sumiram em 24 h", sumiu and ns.Milhar(sumiu) or "dados insuficientes", 0.9, 0.75, 0.36, 1, 1, 1)
    if sumiu then tooltip:AddLine(("Em %s h medidas entre scans: vendidos, vencidos ou cancelados."):format(math.floor(horas + 0.5)), 0.6, 0.6, 0.6, true) end
    local divisao = ns.Tempo.Frase(id)
    if divisao then tooltip:AddLine(divisao, 0.6, 0.6, 0.6, true) end
  end
  local noBanco, visto = ns.Banco.Quantos(id)
  if noBanco > 0 then
    tooltip:AddDoubleLine("Você tem", ("bolsa %s, banco %s"):format(ns.Milhar(tenho), ns.Milhar(noBanco)), 0.9, 0.75, 0.36, 1, 1, 1)
    tooltip:AddLine("Banco visto " .. ns.Idade(visto) .. ".", 0.6, 0.6, 0.6)
  end
  local nomePago, pago = ns.Compras.Pago(id)
  if pago then tooltip:AddDoubleLine(nomePago, Valor(pago), 0.9, 0.75, 0.36, 1, 1, 1) end
  tooltip:AddDoubleLine("Payday", rotulo[1], 0.9, 0.75, 0.36, rotulo[2], rotulo[3], rotulo[4])
  tooltip:AddLine(r.motivo, 0.8, 0.8, 0.8, true)
  if ns.Saque.Travado(id) then tooltip:AddLine("Travado por você.", 0.4, 0.7, 1) end
  if r.quando and time() - r.quando > 86400 then
    tooltip:AddLine("Preços de " .. ns.Idade(r.quando) .. ": vale escanear de novo.", 0.6, 0.6, 0.6, true)
  end
end)

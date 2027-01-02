-- A decisão: anunciar, guardar para a profissão ou pode vender.
local _, ns = ...
local V = {}
ns.Veredito = V

V.ROTULO = {
  equipar  = { "EQUIPAR", 0.85, 0.55, 1.00 },
  anunciar = { "ANUNCIAR", 0.35, 0.85, 0.35 },
  guardar  = { "GUARDAR", 0.40, 0.70, 1.00 },
  vender   = { "PODE VENDER", 1.00, 0.82, 0.30 },
  scan     = { "FALTA ESCANEAR", 0.70, 0.70, 0.70 },
  esperar  = { "ESPERAR", 1.00, 0.60, 0.30 },
  nada     = { "NÃO TEM VENDA", 0.70, 0.70, 0.70 },
}
V.ORDEM = { equipar = 0, anunciar = 1, guardar = 2, esperar = 3, vender = 4, scan = 5, nada = 6 }

-- Ganho mínimo sobre o vendedor para valer a ida ao leilão: 10 cobres por nível.
function V.GanhoMinimo(nivel) return nivel * 10 end

-- Função pura. d = { classe, equipavel, vinculado, vendedor, total, leilao, aVenda, versoes,
--                    pago (média por unidade do que comprou), ja (quantos há fora daqui, para a reserva),
--                    nivel, reserva, fixa, temScan, uso = { estado, nome, precisa, partes, proxima } }
-- Devolve { codigo, motivo, anunciar = quantos anunciar }
local function Decidir(d)
  local uso = d.uso and d.uso.estado
  local prof = d.uso and d.uso.nome or "sua profissão"
  local total = math.max(d.total or 0, 1)

  local function ValeAnunciar(qtd)
    if d.vinculado or not d.leilao or qtd < 1 then return false end
    local liquido = math.floor(d.leilao * (1 - ns.Mercado.TAXA))
    if d.pago and liquido < d.pago then return false end
    local ganho = liquido - d.vendedor
    return ganho > d.vendedor * 0.2 and ganho * qtd >= V.GanhoMinimo(d.nivel)
  end
  local function Alerta()
    if d.versoes then return " Este nome tem versões com bônus diferentes: o preço pode variar." end
    if d.aVenda and d.aVenda <= 2 then return " Só há " .. d.aVenda .. " à venda: o preço é pouco confiável." end
    return ""
  end

  if d.classe == 12 then return { codigo = "guardar", motivo = "Item de missão." } end
  if uso == "ferramenta" then return { codigo = "guardar", motivo = "Ferramenta que seu personagem usa." } end
  if d.melhora then
    local vale = ValeAnunciar(total)
    return { codigo = "equipar", anunciar = vale and total or nil, melhora = d.melhora,
      motivo = ns.Equipamento.Frase(d.melhora) .. (vale and " Mas também vale anunciar: depois de equipar, não dá mais." or "") }
  end
  if uso == "receita" then
    return { codigo = "guardar", motivo = "Receita de " .. prof .. ". Se você já aprendeu, pode vender." }
  end
  if uso == "agora" or uso == "talvez" then
    local function Porque()
      if d.reserva == 0 and (d.ja or 0) > 0 then return ("O que você já tem fora daqui cobre %s."):format(prof) end
      if d.fixa then return ("Guarde %d para %s, a reserva fixa que você escolheu."):format(d.reserva, prof) end
      if d.uso.partes then return ("Guarde %d: "):format(d.reserva) .. ns.Profissoes.Frase(d.uso.partes) .. "." end
      return ("Separo %d por garantia, porque ainda não calculei %s: abra a janela dela uma vez."):format(d.reserva, prof)
    end
    local sobra = (d.total or 0) - d.reserva
    if ValeAnunciar(sobra) then
      return { codigo = "anunciar", anunciar = sobra,
        motivo = Porque() .. (" Anuncie o resto: %d."):format(sobra) .. Alerta() }
    end
    if not d.fixa and d.uso.partes then
      return { codigo = "guardar", motivo = Porque() .. (sobra < 0 and (" Faltam cerca de %d."):format(-sobra)
        or sobra > 0 and (" Sobram %d, mas no leilão não compensa."):format(sobra) or "") }
    end
    if uso == "agora" then return { codigo = "guardar", motivo = "Suas receitas de " .. prof .. " usam este material." } end
    return { codigo = "guardar", motivo = "Parece material de " .. prof .. ". Abra a janela da profissão uma vez para eu conferir." }
  end

  -- Material de receita que você ainda não tem: diz quando ela abre e se vale esperar.
  local x = uso == "depois" and d.uso.proxima
  if x and x.abre then
    local quando = x.falta == 0
      and ("Você já pode aprender %s no treinador: pede %d de %s, e você está no %d."):format(x.receita, x.abre, prof, x.prof.rank)
      or ("%s abre no ponto %d de %s, e você está no %d: %s %d."):format(x.receita, x.abre, prof, x.prof.rank, x.falta == 1 and "falta" or "faltam", x.falta)
    local vale = ValeAnunciar(total)
    if x.perto then
      local n = d.fixa and d.reserva or math.max(0, x.n - (d.ja or 0))
      if ValeAnunciar(total - n) then
        return { codigo = "anunciar", anunciar = total - n,
          motivo = quando .. (n == 0 and " Está perto, mas o que você já tem fora daqui basta. Pode anunciar." or (" Está perto: guarde cerca de %d e anuncie o resto: %d."):format(n, total - n)) .. Alerta() }
      end
      return { codigo = "guardar", anunciar = vale and total or nil,
        motivo = quando .. " Está perto: guarde." .. (vale and " Se preferir ouro agora, também vale anunciar." or "") }
    end
    if vale then
      return { codigo = "anunciar", anunciar = total, motivo = quando .. " Está longe: anuncie agora e compre de novo quando precisar." .. Alerta() }
    end
    return { codigo = "guardar", motivo = quando .. " No leilão não compensa: guarde se tiver espaço." }
  end
  local semPonto = prof .. " usa em receitas que você ainda não tem. Abra a janela dela de novo para eu ver quais."
  if x then
    semPonto = ("%s usa em %s, que você ainda não tem. "):format(prof, x.receita)
      .. (x.visitou and "O treinador que você visitou não mostra em que ponto ela abre."
        or ("Fale com o treinador de %s para eu saber em que ponto ela abre."):format(prof))
  end

  if ValeAnunciar(total) then
    local motivo = d.vendedor > 0
      and ("Paga %.1fx o vendedor, já sem a taxa."):format(d.leilao * (1 - ns.Mercado.TAXA) / d.vendedor)
      or "O vendedor não compra, mas no leilão tem preço."
    if uso == "depois" then motivo = motivo .. " " .. semPonto end
    if d.equipavel then motivo = motivo .. " Veja antes se não é melhor que o seu." end
    return { codigo = "anunciar", anunciar = total, motivo = motivo .. Alerta() }
  end
  if uso == "depois" then
    return { codigo = "guardar", motivo = semPonto }
  end
  if not d.leilao and not d.vinculado and not d.temScan then
    return { codigo = "scan", motivo = "Ainda não tenho os preços. Escaneie o leilão." }
  end
  if d.vendedor <= 0 then
    return { codigo = "nada", motivo = d.leilao and "O vendedor não compra, e no leilão vale muito pouco." or "O vendedor não compra e não achei no leilão." }
  end
  local motivo
  if d.vinculado then motivo = "Vinculado a você: não dá para anunciar."
  elseif not d.leilao then motivo = "Ninguém está anunciando este item."
  else
    local ganho = (math.floor(d.leilao * (1 - ns.Mercado.TAXA)) - d.vendedor) * total
    motivo = ganho > 0 and ("No leilão renderia só %s a mais que no vendedor."):format(ns.Dinheiro(ganho))
      or "O vendedor paga igual ou mais que o leilão, já sem a taxa."
  end
  if uso == "cinza" then motivo = motivo .. " Suas receitas com ele não dão mais ponto." end
  if d.equipavel then motivo = motivo .. " Veja antes se não é melhor que o seu." end
  return { codigo = "vender", motivo = motivo }
end

-- O que você pagou pesa na decisão: vender no prejuízo vira ESPERAR. É aviso, não trava.
function V.Decidir(d)
  local r = Decidir(d)
  local C, pago = ns.Compras, not d.vinculado and d.pago
  if not pago then return r end
  local leilao = d.leilao and math.floor(d.leilao * (1 - ns.Mercado.TAXA)) or 0
  local perda = pago - math.max(leilao, d.vendedor)
  if r.codigo == "vender" and d.vendedor < pago and leilao >= pago then
    return { codigo = "anunciar", anunciar = math.max(d.total or 0, 1),
      motivo = ("Você pagou %s cada: no vendedor dá prejuízo, no leilão não."):format(ns.Dinheiro(pago)) }
  end
  if perda <= 0 then return r end
  local minimo = ns.Dinheiro(C.Minimo(pago))
  if r.codigo == "vender" or r.codigo == "nada" then
    return { codigo = "esperar", motivo = ("Você pagou %s cada. Vender agora dá prejuízo de %s cada, já sem a taxa. Para não perder, anuncie a partir de %s."):format(
      ns.Dinheiro(pago), ns.Dinheiro(perda), minimo) }
  end
  if r.codigo == "guardar" and d.classe ~= 12 and not (d.uso and d.uso.estado == "ferramenta") then
    r.motivo = r.motivo .. (" Se for vender, anuncie a partir de %s para não ter prejuízo."):format(minimo)
  end
  return r
end

-- Item conjurado some sozinho e ninguém compra. Só a dica do jogo conta que ele é assim.
local conjurados = {}
local function Conjurado(itemID)
  if conjurados[itemID] ~= nil then return conjurados[itemID] end
  local dica, aviso = rawget(_G, "C_TooltipInfo"), rawget(_G, "ITEM_CONJURED")
  local dados = dica and aviso and dica.GetItemByID(itemID)
  if not dados or not dados.lines or #dados.lines < 2 then return false end -- a dica ainda não carregou
  local sim = false
  for _, l in ipairs(dados.lines) do if l.leftText == aviso then sim = true end end
  conjurados[itemID] = sim
  return sim
end

-- Entra na lista de vender? Ferramenta de trabalho nunca; no leilão, só o que ele aceita; longe
-- dele, também o que só o vendedor compra.
function V.Vendavel(itemID, info, vinculado)
  if ns.Profissoes.Ferramenta(itemID) then return false end
  if info.vendedor > 0 and not ns.Mercado.aberto then return true end
  return not vinculado and info.classe ~= 12 and not Conjurado(itemID)
end

-- Junta os dados do jogo e decide. total: quantos você tem; ja: os que estão fora desta conta
-- (a bolsa, para um item do banco) e já cobrem parte da reserva da profissão.
function V.Avaliar(itemID, info, vinculado, total, ja)
  local leilao, aVenda, quando, versoes = ns.Mercado.Preco(itemID)
  local uso = ns.Profissoes.Uso(itemID, info)
  local d = {
    classe = info.classe, equipavel = info.equipavel, vinculado = vinculado, vendedor = info.vendedor,
    total = total, leilao = leilao, aVenda = aVenda, versoes = versoes and info.equipavel,
    nivel = UnitLevel("player"), reserva = math.max(0, ns.Profissoes.Reserva(uso) - (ja or 0)), ja = ja, fixa = ns.db.opcoes.reservaFixa ~= nil, temScan = quando ~= nil,
    uso = uso, pago = ns.Compras.Media(itemID),
    melhora = info.equipavel and ns.Equipamento.Comparar(itemID, info.link, info) or nil,
  }
  local r = V.Decidir(d)
  r.leilao, r.aVenda, r.quando, r.vendedor, r.versoes = leilao, aVenda, quando, info.vendedor, d.versoes
  return r
end

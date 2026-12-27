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
  nada     = { "NÃO TEM VENDA", 0.70, 0.70, 0.70 },
}
V.ORDEM = { equipar = 0, anunciar = 1, guardar = 2, vender = 3, scan = 4, nada = 5 }

-- Ganho mínimo sobre o vendedor para valer a ida ao leilão: 10 cobres por nível.
function V.GanhoMinimo(nivel) return nivel * 10 end

-- Função pura. d = { classe, equipavel, vinculado, vendedor, total, leilao, aVenda, versoes,
--                    nivel, reserva, temScan, uso = { estado, nome } }
-- Devolve { codigo, motivo, anunciar = quantos anunciar }
function V.Decidir(d)
  local uso = d.uso and d.uso.estado
  local prof = d.uso and d.uso.nome or "sua profissão"
  local total = math.max(d.total or 0, 1)

  local function ValeAnunciar(qtd)
    if d.vinculado or not d.leilao or qtd < 1 then return false end
    local ganho = math.floor(d.leilao * (1 - ns.Mercado.TAXA)) - d.vendedor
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
    local sobra = (d.total or 0) - d.reserva
    if ValeAnunciar(sobra) then
      return { codigo = "anunciar", anunciar = sobra,
        motivo = ("Guarde %d para %s e anuncie os outros %d."):format(d.reserva, prof, sobra) .. Alerta() }
    end
    if uso == "agora" then return { codigo = "guardar", motivo = "Suas receitas de " .. prof .. " usam este material." } end
    return { codigo = "guardar", motivo = "Parece material de " .. prof .. ". Abra a janela da profissão uma vez para eu conferir." }
  end

  if ValeAnunciar(total) then
    local motivo = d.vendedor > 0
      and ("Paga %.1fx o vendedor, já sem a taxa."):format(d.leilao * (1 - ns.Mercado.TAXA) / d.vendedor)
      or "O vendedor não compra, mas no leilão tem preço."
    if uso == "depois" then motivo = motivo .. " " .. prof .. " usa em receitas que você ainda não tem." end
    if d.equipavel then motivo = motivo .. " Veja antes se não é melhor que o seu." end
    return { codigo = "anunciar", anunciar = total, motivo = motivo .. Alerta() }
  end
  if uso == "depois" then
    return { codigo = "guardar", motivo = prof .. " vai usar em receitas que você ainda não tem." }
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
  else motivo = "No leilão não compensa o trabalho." end
  if uso == "cinza" then motivo = motivo .. " Suas receitas com ele não dão mais ponto." end
  if d.equipavel then motivo = motivo .. " Veja antes se não é melhor que o seu." end
  return { codigo = "vender", motivo = motivo }
end

-- Junta os dados do jogo e decide. total: quantos você tem.
function V.Avaliar(itemID, info, vinculado, total)
  local leilao, aVenda, quando, versoes = ns.Mercado.Preco(itemID)
  local d = {
    classe = info.classe, equipavel = info.equipavel, vinculado = vinculado, vendedor = info.vendedor,
    total = total, leilao = leilao, aVenda = aVenda, versoes = versoes and info.equipavel,
    nivel = UnitLevel("player"), reserva = ns.db.opcoes.reserva, temScan = quando ~= nil,
    uso = ns.Profissoes.Uso(itemID, info),
    melhora = info.equipavel and ns.Equipamento.Comparar(itemID, info.link, info) or nil,
  }
  local r = V.Decidir(d)
  r.leilao, r.aVenda, r.quando, r.vendedor, r.versoes = leilao, aVenda, quando, info.vendedor, d.versoes
  return r
end

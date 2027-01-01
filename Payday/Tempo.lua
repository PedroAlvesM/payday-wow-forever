-- Tempo restante dos anúncios, lido só na conferência de Oportunidades de compra.
-- Comparo duas conferências do mesmo item: o que sumiu antes da hora de vencer é provável venda (ou
-- foi cancelado); o que sumiu depois pode ter vencido. Sem o tempo de todos os anúncios, não divido.
local _, ns = ...
local T = {}
ns.Tempo = T

local DIA = 86400
local MAX_FAIXAS = 100 -- preços diferentes guardados por item
local MIN_HORAS = 1

local function Resta(a)
  if a.segundos then return a.segundos end
  return a.tempo and (C_AuctionHouse.GetTimeLeftBandInfo(a.tempo)) or nil
end

---------------------------------------------------------------- teste: o jogo informa o tempo?
function T.Recomecar() ns.db.tempo = { quando = time() } end

local function Anotar(anuncios, commodity)
  if not ns.db.tempo then T.Recomecar() end
  local tipo = commodity and "material" or "avulso"
  local x = ns.db.tempo[tipo] or { itens = 0, linhas = 0, segundos = 0, faixa = 0 }
  ns.db.tempo[tipo] = x
  x.itens = x.itens + 1
  for _, a in ipairs(anuncios) do
    x.linhas = x.linhas + 1
    if a.segundos then x.segundos = x.segundos + 1 elseif a.tempo then x.faixa = x.faixa + 1 end
    local s = Resta(a)
    if s then x.menor, x.maior = math.min(x.menor or s, s), math.max(x.maior or s, s) end
  end
end

local function Horas(s) return s < 3600 and math.floor(s / 60) .. " min" or math.floor(s / 3600) .. " h" end

function T.Relatorio()
  local d, t = ns.db.tempo, {}
  if not d or not (d.material or d.avulso) then
    return { "ainda não testei o tempo dos anúncios. No leilão, abra Oportunidades de compra, espere a conferência terminar e repita /payday tempo." }
  end
  t[1] = "teste do tempo dos anúncios, " .. ns.Idade(d.quando) .. ":"
  for _, q in ipairs({ { "material", "material" }, { "avulso", "equipamento e itens avulsos" } }) do
    local x = d[q[1]]
    if not x or x.linhas == 0 then t[#t + 1] = q[2] .. ": nenhum anúncio lido desta vez."
    else
      t[#t + 1] = ("%s: %d anúncios de %d itens; tempo exato em %d, faixa de tempo em %d%s."):format(q[2], x.linhas, x.itens, x.segundos, x.faixa,
        x.menor and (", de " .. Horas(x.menor) .. " a " .. Horas(x.maior)) or "")
      t[#t + 1] = x.segundos + x.faixa == x.linhas and "|cff60e060Veio completo: dá para separar provável venda de vencido.|r"
        or x.segundos + x.faixa == 0 and "|cffffb060Veio vazio: aqui mostro só o que sumiu.|r"
        or "|cffffb060Veio só em parte: divido apenas os itens com o tempo de todos os anúncios.|r"
    end
  end
  return t
end

---------------------------------------------------------------- comparação
-- anuncios: a leitura de agora. completo: vieram todos, e não só a primeira página.
function T.Conferi(id, anuncios, commodity, equipavel, completo)
  Anotar(anuncios, commodity)
  local d, agora = ns.Mercado.Dados(), time()
  d.fotos = d.fotos or {}
  for k, f in pairs(d.fotos) do if f.quando < agora - DIA then d.fotos[k] = nil end end
  local antes = d.fotos[id]
  d.fotos[id] = nil
  -- Por preço, e não por anúncio: o jogo junta anúncios iguais numa linha só.
  local foto, ordem = { quando = agora, faixas = {}, eventos = {}, ate = not completo and 0 or nil }, {}
  for _, a in ipairs(anuncios) do
    if a.preco and a.preco > 0 then
      local s = Resta(a)
      if not s then return end
      local k = (equipavel and (a.nome or "") .. ":" or "") .. a.preco
      local f = foto.faixas[k]
      if not f then
        f = { preco = a.preco, n = 0 }
        foto.faixas[k], ordem[#ordem + 1] = f, k
      end
      f.n, f.meu = f.n + (commodity and a.qtd or a.vezes or 1), f.meu or a.meu or nil
      f.fim = math.min(f.fim or math.huge, agora + s) -- o que vence primeiro
      if foto.ate then foto.ate = math.max(foto.ate, a.preco) end
    end
  end
  if #ordem > MAX_FAIXAS then
    table.sort(ordem, function(x, y) return foto.faixas[x].preco < foto.faixas[y].preco end)
    foto.ate = foto.faixas[ordem[MAX_FAIXAS]].preco
    for i = MAX_FAIXAS + 1, #ordem do foto.faixas[ordem[i]] = nil end
  end
  if antes then
    for _, e in ipairs(antes.eventos) do if e.de >= agora - DIA then table.insert(foto.eventos, e) end end
    if not antes.comprei and agora > antes.quando then
      local e = { de = antes.quando, ate = agora, sobra = 0, venceu = 0 }
      -- Acima do último preço que vi numa das duas leituras, não sei se sumiu.
      local ate = math.min(antes.ate or math.huge, foto.ate or math.huge)
      for k, f in pairs(antes.faixas) do
        local nova = foto.faixas[k]
        local sumiu = f.preco < ate and not f.meu and not (nova and nova.meu) and f.n - (nova and nova.n or 0) or 0
        if sumiu > 0 then
          local onde = agora < f.fim and "sobra" or "venceu"
          e[onde] = e[onde] + sumiu
        end
      end
      table.insert(foto.eventos, e)
    end
  end
  d.fotos[id] = foto
end

-- O que eu mesmo comprei não é saída do mercado: a próxima comparação deste item recomeça.
function T.Comprei(id)
  local f = ns.Mercado.Dados().fotos
  if f and f[id] then f[id].comprei = true end
end

-- Nas últimas 24 h: quantos sumiram com tempo sobrando, quantos podem ter vencido e em quantas horas medidas.
function T.Divisao(id)
  local f = ns.Mercado.Dados().fotos
  f = f and f[id]
  if not f then return nil end
  local sobra, venceu, horas = 0, 0, 0
  for _, e in ipairs(f.eventos) do
    if e.de >= time() - DIA then sobra, venceu, horas = sobra + e.sobra, venceu + e.venceu, horas + (e.ate - e.de) / 3600 end
  end
  if horas < MIN_HORAS or sobra + venceu == 0 then return nil end
  return sobra, venceu, horas
end

function T.Frase(id)
  local sobra, venceu, horas = T.Divisao(id)
  return sobra and ("Entre conferências (%s h): %s sumiram com tempo sobrando, provável venda; %s podem ter vencido."):format(
    math.floor(horas + 0.5), ns.Milhar(sobra), ns.Milhar(venceu)) or nil
end

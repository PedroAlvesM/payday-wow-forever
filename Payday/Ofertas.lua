-- Oportunidades de compra (no código, "ofertas"): barato para revender ou para usar na profissão,
-- Compra direta ou lance. Entra o item que o ouro de agora compra pelo menos um; a faixa que passa
-- do ouro aparece marcada, e quem escolhe é o jogador.
-- 1) o scan aponta suspeitos; 2) cada um é conferido ao vivo; 3) a compra é conferida de novo e
-- só acontece no segundo aperto do jogador. Nada aqui compra sozinho.
local _, ns = ...
local O = { lista = {} }
ns.Ofertas = O

local MAX_COM_GUIA = 50 -- com os dados do TSM há mais candidatos que valem a conferência
local MAX_BARATOS, MAX_LANCES, MAX_NPC, MOSTRAR = 30, 10, 10, 30
local SCANS_MEDIO = 3 -- scans em horários diferentes para eu falar em preço médio
local LISTA_VALE = 48 * 3600 -- depois disso, todo anúncio da lista salva já venceu
local SCAN_SERVE = 2 * 3600 -- até quando a aba Oportunidades de compra usa o scan salvo em vez de escanear sozinha
local FORA = 3 -- anúncio acima de 3x o mais barato dos outros está fora da curva: não serve de base
local SALTO = 20 -- revenda acima de 20x o que se paga é anúncio absurdo, não preço de mercado
local CAIU = 10 -- baratos somando mais de 10x o resto do mercado: o preço caiu, não é oportunidade
local ESPERA_HISTORICO = 3 * 3600 -- scans seguidos contam como um só

---------------------------------------------------------------- histórico de preços
-- d.hist[id] = até 5 menores preços, de scans com pelo menos 3 h entre eles.
local function Mediana(h)
  if not h or #h == 0 then return nil, 0 end
  local t = {}
  for i, v in ipairs(h) do t[i] = v end
  table.sort(t)
  return t[math.floor((#t + 1) / 2)], #t
end
O.Mediana = Mediana

local function Guardar(d, preco)
  if d.histQuando and time() - d.histQuando < ESPERA_HISTORICO then return end
  d.histQuando = time()
  for id, p in pairs(preco) do
    local h = d.hist[id] or {}
    h[#h + 1] = p
    if #h > 5 then table.remove(h, 1) end
    d.hist[id] = h
  end
end

---------------------------------------------------------------- avaliação (funções puras)
-- Por quanto dá para revender, olhando os outros anúncios (do mais barato ao mais caro) e o histórico.
-- Devolve preço, confiança ("boa" ou "fraca"), scans, quantos anúncios servem de base, a média
-- deles e quantos ficaram fora da curva. "vezes": anúncios iguais que o jogo junta numa linha só. nil = sem base para dizer. A revenda fica
-- abaixo do próximo anúncio, que venderia antes; se forem poucos, abaixo da primeira quantidade grande,
-- e o último valor diz quantos ficam na frente.
-- guia: o que o TSM diz do item (ver Guia.lua). Com ele, a revenda nunca passa do preço de venda da
-- região; false = vende pouco, então não aposto.
function O.Revenda(outros, hist, dia, guia)
  if guia == false then return end
  local h, n = Mediana(hist)
  local base, soma, total = 0, 0, 0
  for _, a in ipairs(outros) do
    local n = a.vezes or 1
    total = total + n
    if a.preco <= outros[1].preco * FORA then base, soma = base + n, soma + a.preco * n end
  end
  if n < 3 and base < 3 and not guia then return end
  local parede, frente = ns.Mercado.Parede(outros, dia)
  local proximo = outros[1] and math.max(1, (parede or outros[1].preco) - 1)
  if guia then proximo = math.min(proximo or guia.preco, guia.preco) end
  local media = base > 0 and math.floor(soma / base + 0.5) or nil
  local revenda = math.min(h or proximo, proximo or h)
  if not parede or revenda < outros[1].preco then frente = nil end
  return revenda, (guia or n >= 3) and base >= 3 and "boa" or "fraca", n, base, media, total - base, frente
end
-- O que fica à venda depois da compra: quantos ao todo e quantos na quantidade que segura o preço.
local function Resto(outros, dia)
  local total, primeiros = 0, 0
  for _, a in ipairs(outros) do
    local n = a.vezes or a.qtd or 1
    total = total + n
    if a.preco == outros[1].preco then primeiros = primeiros + n end
  end
  local _, _, muro = ns.Mercado.Parede(outros, dia)
  return total, muro or primeiros
end
-- Quantos dá para vender num dia, pelo TSM e pelo que vejo sair deste leilão: não sugiro mais que isso.
local function PorVez(o)
  return o.guia and math.max(1, math.floor(math.min(o.guia.dia, o.dia or o.guia.dia))) or nil
end
local function Absurda(revenda, custo, qtd) return revenda * qtd > custo * SALTO end

-- Quanto custa levar as primeiras q unidades.
function O.Custo(niveis, q)
  local custo = 0
  for _, l in ipairs(niveis) do
    local n = math.min(q, l.qtd)
    custo, q = custo + n * l.preco, q - n
    if q <= 0 then break end
  end
  return custo
end

local function Liquido(revenda) return math.floor(revenda * (1 - ns.Mercado.TAXA)) end

-- c = { vendedor, hist, nivel, teto (o dinheiro de agora),
--       uso (nome da profissão que usa o material), falta (quantos ainda guardar) }
local function Aceita(c, custo, qtd, revenda)
  local ganho = Liquido(revenda) * qtd - custo
  if ganho < ns.Veredito.GanhoMinimo(c.nivel) or ganho < custo * 0.25 then return nil end
  return ganho
end
local function Certo(c, custo, qtd)
  local ganho = c.vendedor * qtd - custo
  return ganho >= ns.Veredito.GanhoMinimo(c.nivel) and ganho or nil
end

-- Cada faixa de preço que vale a pena vira uma linha da lista: no máximo FAIXAS por item, sempre com
-- a última, que é a que rende mais.
local FAIXAS = 5
local function Escalonar(t)
  while #t > FAIXAS do table.remove(t, #t - 1) end
  return t
end

-- Mercadoria empilhável: o jogo vende sempre a partir da unidade mais barata.
function O.AvaliarMercadoria(anuncios, c)
  local compraveis, outrosMeus = {}, {}
  for _, a in ipairs(anuncios) do
    if a.meu then outrosMeus[#outrosMeus + 1] = a else compraveis[#compraveis + 1] = a end
  end
  local certo
  do -- abaixo do que o vendedor paga: não depende de revender
    local qtd, custo, niveis = 0, 0, {}
    for _, a in ipairs(compraveis) do
      if a.preco >= c.vendedor then break end
      local n = math.min(a.qtd, math.floor((c.teto - custo) / a.preco))
      if n < 1 then break end
      niveis[#niveis + 1] = { preco = a.preco, qtd = n }
      qtd, custo = qtd + n, custo + n * a.preco
      if n < a.qtd then break end
    end
    local ganho = qtd > 0 and Certo(c, custo, qtd)
    if ganho then certo = { tipo = "comprar", confianca = "certo", qtd = qtd, max = qtd, custo = custo, ganho = ganho, niveis = niveis, unidade = c.vendedor } end
  end
  local melhor
  local faixas = {}
  local qtd, custo, niveis = 0, 0, {}
  local h, vistos = Mediana(c.hist)
  for i, a in ipairs(compraveis) do
    -- Levando a faixa inteira, não sobra ninguém vendendo no preço barato. Se ela passa do ouro,
    -- aparece como aposta: a parte que não couber concorre na revenda.
    if a.preco > c.teto and i == 1 then break end
    qtd, custo = qtd + a.qtd, custo + a.qtd * a.preco
    niveis[i] = { preco = a.preco, qtd = a.qtd }
    local outros, resto = {}, 0
    for _, m in ipairs(outrosMeus) do outros[#outros + 1], resto = m, resto + (m.qtd or 1) end
    for j = i + 1, #compraveis do outros[#outros + 1], resto = compraveis[j], resto + compraveis[j].qtd end
    table.sort(outros, function(x, y) return x.preco < y.preco end)
    local revenda, confianca, scans, base, media, fora, frente = O.Revenda(outros, c.hist, c.dia, c.guia)
    if revenda and a.preco * 1.25 <= Liquido(revenda) and (c.guia or not Absurda(revenda, custo, qtd)) and (resto == 0 or qtd <= resto * CAIU) then
      if custo > c.teto then confianca = "fraca" end
      local ganho = Aceita(c, custo, qtd, revenda)
      local porVez = PorVez(c)
      -- Depois da primeira linha, só entra a faixa que dá para vender em um dia.
      if ganho and (#faixas == 0 or not porVez or qtd <= porVez) then
        local copia = {}
        for j, l in ipairs(niveis) do copia[j] = l end
        local f = { tipo = "comprar", confianca = confianca, qtd = qtd, max = qtd, custo = custo, ganho = ganho, niveis = copia,
          unidade = Liquido(revenda), revenda = revenda, scans = scans, outros = base, fora = fora, media = media, frente = frente, dia = c.dia, guia = c.guia }
        f.resto, f.muro = Resto(outros, c.dia)
        faixas[#faixas + 1] = f
        if custo <= c.teto and (not melhor or ganho > melhor.ganho) then melhor = f end
      end
    end
  end
  -- O ganho certo vale mais que uma aposta só um pouco maior.
  if certo and (not melhor or certo.ganho * 2 >= melhor.ganho) then melhor, faixas = certo, { certo } end
  -- Material da profissão mais barato que o normal: vale para usar, mesmo sem revenda.
  if not melhor and c.uso and h and vistos >= 2 then
    qtd, custo, niveis = 0, 0, {}
    for _, a in ipairs(compraveis) do
      if a.preco > h * 0.8 then break end
      local n = math.min(a.qtd, c.falta - qtd, math.floor((c.teto - custo) / a.preco))
      if n < 1 then break end
      niveis[#niveis + 1] = { preco = a.preco, qtd = n }
      qtd, custo = qtd + n, custo + n * a.preco
    end
    local economia = h * qtd - custo
    if qtd > 0 and not Absurda(h, custo, qtd) and economia >= ns.Veredito.GanhoMinimo(c.nivel) then
      melhor = { tipo = "comprar", confianca = "usar", qtd = qtd, max = qtd, custo = custo, ganho = economia, niveis = niveis, unidade = h, scans = vistos }
      faixas = { melhor }
    end
  end
  faixas = Escalonar(faixas)
  for _, f in ipairs(faixas) do f.uso = c.uso end
  return faixas
end

-- Item avulso: dos que estão baratos assim, quantos o ouro não compra. Eles vendem antes da revenda.
local function SobraItem(o, dinheiro)
  local n = (o.iguais or 0) + 1 - math.floor(dinheiro / o.custo)
  return n > 0 and n or nil
end

-- Item avulso: cada anúncio é um leilão, com compra direta, lance ou os dois.
function O.AvaliarItem(anuncios, c)
  local compras, lance = {}, nil
  local function Julgar(a, custo, tipo)
    if custo > c.teto and (tipo == "lance" or c.equipavel) then return nil end
    local outros, iguais, resto, daqui = {}, (a.vezes or 1) - 1, 0, 1
    if tipo == "lance" then iguais = 0 end
    for _, b in ipairs(anuncios) do
      if b ~= a and b.preco and b.preco > 0 and (not c.equipavel or b.nome == a.nome) then
        local n = b.vezes or 1
        if b.preco > custo * 1.05 then outros[#outros + 1], resto = b, resto + n
        elseif not b.meu then
          iguais = iguais + n
          if b.preco == custo then daqui = daqui + n end
        end
      end
    end
    table.sort(outros, function(x, y) return x.preco < y.preco end)
    local o
    local ganho = Certo(c, custo, 1)
    if ganho then o = { confianca = "certo", ganho = ganho, unidade = c.vendedor } end
    -- O bônus do equipamento muda o preço: ali o histórico por item não serve.
    local revenda, confianca, scans, base, media, fora, frente = O.Revenda(outros, not c.equipavel and c.hist or nil, c.dia, c.guia)
    -- Lance começa baixo de propósito: a comparação é com a compra direta do mesmo anúncio.
    if revenda and c.varia then confianca = "fraca" end -- a média da região mistura os bônus
    if revenda and not c.guia and Absurda(revenda, a.preco and a.preco > custo and a.preco or custo, 1) then revenda = nil end
    -- Se o ouro não compra todos os baratos, os que sobram vendem antes: vira aposta.
    local sobra = tipo == "comprar" and SobraItem({ iguais = iguais, custo = custo }, c.teto) or nil
    if sobra then confianca = "fraca" end
    if tipo == "comprar" and resto > 0 and iguais + 1 > resto * CAIU then revenda = nil end
    ganho = revenda and Aceita(c, custo, 1, revenda)
    if ganho and (not o or ganho > o.ganho * 2) then
      o = { confianca = confianca, ganho = ganho, unidade = Liquido(revenda), revenda = revenda, scans = scans, outros = base, fora = fora, media = media, sobra = sobra, frente = frente, dia = c.dia, guia = c.guia }
      o.resto, o.muro = Resto(outros, c.dia)
    end
    if not o then return nil end
    o.tipo, o.custo, o.qtd, o.max, o.leilao, o.link, o.iguais = tipo, custo, 1, 1, a.id, a.link, iguais
    if tipo == "comprar" then o.disponiveis = (a.vezes or 1) - 1 + daqui end
    o.tempo, o.segundos = a.tempo, a.segundos
    return o
  end
  local ja = {}
  for _, a in ipairs(anuncios) do
    if not a.meu then
      local x = a.preco and a.preco > 0 and Julgar(a, a.preco, "comprar")
      -- Anúncios do mesmo preço são a mesma linha.
      local k = a.preco .. ":" .. (c.equipavel and a.nome or "")
      if x and not ja[k] then ja[k], compras[#compras + 1] = true, x end
      if a.lance and a.lance > 0 and not a.lanceMeu and (not a.preco or a.preco <= 0 or a.lance < a.preco) then
        local y = Julgar(a, a.lance, "lance")
        if y and (not lance or y.ganho > lance.ganho) then lance = y end
      end
    end
  end
  local r = {}
  table.sort(compras, function(x, y) if x.ganho ~= y.ganho then return x.ganho > y.ganho end return x.leilao < y.leilao end)
  local compra -- a melhor que o ouro compra
  for _, x in ipairs(compras) do if x.custo <= c.teto then compra = x break end end
  -- Sem ouro nem para o anúncio mais barato, o item não entra.
  local minimo
  for _, a in ipairs(anuncios) do
    if not a.meu and a.preco and a.preco > 0 and (not minimo or a.preco < minimo) then minimo = a.preco end
  end
  if minimo and minimo > c.teto then compras = {} end
  for _, x in ipairs(compras) do x.minimo = minimo end
  for i = 1, math.min(FAIXAS, #compras) do r[i] = compras[i] end
  table.sort(r, function(x, y) if x.custo ~= y.custo then return x.custo < y.custo end return x.leilao < y.leilao end)
  -- O lance só interessa se render bem mais que comprar na hora.
  if lance and (not compra or lance.ganho >= compra.ganho * 1.2) then r[#r + 1] = lance end
  return r
end

-- Quanto sugiro gastar em cada compra, em parte do dinheiro de agora. É só sugestão: a quantidade
-- já vem preenchida com ela, e LB/RB vão até o.max, o fim da faixa.
local PARTE = { certo = 0.5, boa = 0.25, usar = 0.25, fraca = 0.1 }
-- As faixas de preço da oportunidade, do mais barato ao mais caro. Cada uma soma as anteriores:
-- comprando até ali, quantos são (q), quanto custa e por quanto dá para vender agora.
-- Levando só parte, os baratos que sobram vendem antes: a revenda fica abaixo deles, a não ser que
-- sejam poucos perto do que vem depois. Não conto com eles acabarem.
local function Agora(o, q)
  local final, sobra = o.revendaFinal, o.max - q
  if sobra <= 0 then return final end
  local frente = sobra + (o.frente or 0)
  if o.muro and ns.Mercado.Poucos(frente, o.muro, sobra + o.resto, o.dia) then return final end
  for _, l in ipairs(o.niveis) do
    if q < l.qtd then return math.max(1, math.min(final, l.preco - 1)) end
    q = q - l.qtd
  end
  return final
end
function O.Linhas(o)
  if not o.niveis then return nil end
  o.revendaFinal = o.revendaFinal or o.revenda
  local r, q = {}, 0
  for i, l in ipairs(o.niveis) do
    local n = math.min(l.qtd, o.max - q)
    if n <= 0 then break end
    q = q + n
    local x = { n = n, preco = l.preco, q = q, custo = O.Custo(o.niveis, q) }
    if o.revendaFinal then
      x.revenda = Agora(o, q)
      x.ganho = Liquido(x.revenda) * q - x.custo
    else x.ganho = o.unidade * q - x.custo end
    r[i] = x
  end
  return r
end
local function Levar(o, q)
  o.qtd = q
  if not o.niveis then return end
  o.custo = O.Custo(o.niveis, q)
  o.revendaFinal = o.revendaFinal or o.revenda
  if o.revendaFinal then
    o.revenda = Agora(o, q)
    o.unidade = Liquido(o.revenda)
  end
  o.ganho = o.unidade * q - o.custo
end
-- A quantidade que mais rende vendendo pelo preço de agora, gastando até este dinheiro. nil = nenhuma
-- compensa. Só nas linhas que dependem de revender.
local function Melhor(o, dinheiro)
  local melhor, cabem, custo, porVez = nil, 0, 0, PorVez(o) or math.huge
  local function Ver(q, gasto)
    local ganho = q > 0 and Aceita({ nivel = UnitLevel("player") }, gasto, q, Agora(o, q))
    if ganho and (not melhor or ganho > melhor.ganho) then melhor = { q = q, ganho = ganho } end
  end
  for _, x in ipairs(O.Linhas(o)) do
    if x.custo <= dinheiro and x.q <= porVez then Ver(x.q, x.custo) end
    local n = math.min(x.n, math.floor((dinheiro - custo) / x.preco), porVez - cabem)
    if n > 0 then cabem, custo = cabem + n, custo + n * x.preco end
    if n < x.n then break end
  end
  Ver(cabem, custo)
  return melhor and melhor.q
end
-- Dá lucro com este dinheiro, vendendo pelo preço de agora? É o que mantém o item na lista.
function O.Vale(o, dinheiro)
  if not o.revenda then return (o.niveis and o.niveis[1].preco or o.minimo or o.custo) <= dinheiro end
  if o.niveis then return Melhor(o, dinheiro) ~= nil end
  if o.custo > dinheiro then return false end
  local sobra = SobraItem(o, dinheiro)
  return not sobra or (o.muro and ns.Mercado.Poucos(sobra + (o.frente or 0), o.muro, sobra + o.resto, o.dia)) or false
end
function O.Sugerir(o, dinheiro)
  o.gastar = math.floor(dinheiro * PARTE[o.confianca])
  local q, minimo = o.max, 1
  if o.niveis and o.revenda then
    O.Linhas(o) -- guarda a revenda da faixa inteira
    -- Se o que sugiro gastar não dá lucro, a linha vem com a menor compra que dá: a que cabe no ouro.
    q = Melhor(o, o.gastar) or 0
    minimo = Melhor(o, dinheiro) or math.min(o.max, PorVez(o) or o.max)
  elseif o.niveis then
    while q > 0 and O.Custo(o.niveis, q) > o.gastar do q = q - 1 end
  elseif o.custo > o.gastar then q = 0 end
  o.sugerido = q -- 0: nem uma unidade cabe na sugestão
  -- A primeira linha do item já vem com a quantidade sugerida; as outras são a faixa inteira.
  if not o.escolhida then Levar(o, (o.faixa or 1) > 1 and o.max or q > 0 and q or minimo) end
end

---------------------------------------------------------------- vendedor do jogo (NPC)
-- Quantos vendedores que atendem a facção do jogador vendem o item, e quantos ao todo. Quem sabe é o
-- banco do Questie, pela consulta que ele abre para outros addons; sem ele instalado, nil. Ele não
-- diz o preço nem o estoque.
local questie
local vendem, todos = {}, {}
function O.Vendedores(id)
  if questie == nil then
    local pedir = rawget(_G, "GetLibQuestieDB")
    local ok, lib = pcall(function() return pedir and pedir(6, "Payday", ns.Log) end)
    questie = ok and lib or false
  end
  if not questie or not id then return nil end
  if vendem[id] == nil then
    local lado = (UnitFactionGroup("player") or ""):sub(1, 1)
    local ok, n, total = pcall(function()
      local n, quem = 0, questie.Item.Get(id, "vendors") or {}
      for _, npc in ipairs(quem) do
        local f = questie.Npc.Get(npc, "friendlyToFaction")
        if f and (f:find(lado, 1, true) or lado == "N") then n = n + 1 end
      end
      return n, #quem
    end)
    vendem[id], todos[id] = ok and n or 0, ok and total or 0
  end
  if vendem[id] > 0 then return vendem[id], todos[id] end
end

-- Um vendedor do jogo também vende o item. Devolve o preço de cada um, se o jogador já abriu a loja;
-- se atrapalha a revenda; quantos vendem; e se a loja mostrou quantidade fixa.
local function Loja(o)
  local id = o.itemID
  if not id then return end
  local loja = ns.db.loja[id]
  if loja then return loja, o.confianca ~= "certo" and (o.confianca == "usar" and o.custo / o.qtd or o.revenda) >= loja end
  local n = O.Vendedores(id)
  if ns.db.limitado[id] then return ns.db.limitado[id], false, n, true end
  return nil, n ~= nil and o.confianca ~= "certo", n
end
function O.Npc(id) return (ns.db.loja[id] or ns.db.limitado[id] or O.Vendedores(id)) ~= nil end

-- O que NPC vende só aparece com "Mostrar itens vendidos por NPCs" marcado.
function O.Escondida(o) return not ns.db.opcoes.mostrarNpc and O.Npc(o.itemID) end
function O.Escondidas()
  local n, visto = 0, {}
  for _, o in ipairs(O.lista) do
    local k = o.grupo or o.chave
    if not visto[k] and O.Escondida(o) then n, visto[k] = n + 1, true end
  end
  return n
end
function O.Vazio()
  local n = O.Escondidas()
  if n > 0 then return ("Só achei o que NPCs também vendem (%d %s). Para ver, marque Mostrar itens vendidos por NPCs."):format(n, n == 1 and "item escondido" or "itens escondidos") end
  local aviso = ns.Guia.Aviso()
  if O.mensagem and O.pouco and O.pouco > 0 then return O.mensagem .. (" Deixei de fora %d que pareciam baratos, mas vendem pouco na região."):format(O.pouco) .. (aviso and "\n" .. aviso or "") end
  return (O.mensagem or "Escaneie para procurar oportunidades de compra.") .. (aviso and "\n" .. aviso or "")
end

---------------------------------------------------------------- suspeitos do scan
local preparo, fila, busca, pausada
local compra -- a compra em andamento: ver a parte de compra, mais abaixo

---------------------------------------------------------------- lista salva
-- A aba abre com a última lista, marcada como antiga, enquanto os preços são conferidos de novo.
local Caber
local abriu
function O.Salvar()
  local itens = {}
  for _, o in ipairs(O.lista) do
    local c = {}
    for k, x in pairs(o) do c[k] = x end
    -- O jogo devolve os dados do item; o tempo que faltava ao leilão não vale mais.
    c.info, c.antiga, c.tempo, c.segundos, c.escolhida = nil, nil, nil, nil, nil
    itens[#itens + 1] = c
  end
  ns.char.ofertas = { mercado = ns.Mercado.Chave(), itens = itens }
end

function O.Abrir()
  if abriu or not ns.Mercado.aberto then return end
  abriu = true
  local salva = ns.char.ofertas
  if #O.lista > 0 or O.quando or not salva or salva.mercado ~= ns.Mercado.Chave() then return end
  local function Por(itens, vez)
    local falta, tem = {}, {}
    for _, o in ipairs(O.lista) do tem[o.chave] = true end
    for _, s in ipairs(itens) do
      local info = ns.InfoItem(s.itemID)
      if time() - s.visto > LISTA_VALE or tem[s.chave] then -- venceu, ou já conferi de novo
      elseif s.tipo == "comprar" and s.revenda and not s.guia and ns.Guia.Tem() then -- de antes dos dados de venda
      elseif s.tipo == "comprar" and s.revenda and not s.guia and Absurda(s.revenda, s.custo, s.qtd) then -- lista de uma versão anterior
      elseif not info then falta[#falta + 1] = s
      elseif info.qualidade == 0 then -- cinza não é oportunidade
      else
        local o = {}
        for k, x in pairs(s) do o[k] = x end
        o.info, o.antiga = info, true
        O.lista[#O.lista + 1] = o
      end
    end
    Caber()
    -- Item que o jogo ainda não carregou: tenta de novo, enquanto a conferência não começou.
    if #falta > 0 and vez < 4 then
      C_Timer.After(1, function()
        if not abriu or O.quando then return end
        Por(falta, vez + 1)
        ns.Painel.OfertasMudou()
      end)
    end
  end
  Por(salva.itens, 1)
end

-- Tira da lista as entradas do item (ou todas as antigas, sem id). A que está sendo comprada fica.
local function Limpar(id)
  for i = #O.lista, 1, -1 do
    local o = O.lista[i]
    if (id and o.itemID == id or not id and o.antiga) and not (compra and compra.o == o) then table.remove(O.lista, i) end
  end
end
local function Envelhecer() for _, o in ipairs(O.lista) do o.antiga = true end end

-- O preço do vendedor só vem depois que o jogo carrega o item. Guardo, porque não muda.
local function Vendedor(id)
  local v = ns.db.vendedor[id]
  if v then return v end
  local info = ns.InfoItem(id)
  if info then ns.db.vendedor[id] = info.vendedor return info.vendedor end
end

-- Profissão que usa o material agora e quantos faltam para a reserva.
local function UsoDe(id, info)
  if not info or info.equipavel then return nil end
  local u = ns.Profissoes.Uso(id, info)
  if not u or (u.estado ~= "agora" and u.estado ~= "talvez") then return nil end
  local falta = ns.Profissoes.Reserva(u) - (C_Item.GetItemCount(id) or 0)
  if falta > 0 then return u.nome, falta end
end

function O.Suspeitos() return fila and #fila or nil end

-- Item cinza não é oportunidade: quase ninguém compra, e o preço anunciado não diz nada.
local function Cinza(info) return info ~= nil and info.qualidade == 0 end
local function Escolher(p)
  local dinheiro, nivel = GetMoney(), UnitLevel("player")
  local teto = dinheiro
  local baratos, lances, npcs = {}, {}, {}
  local maximo = ns.Guia.Tem() and MAX_COM_GUIA or MAX_BARATOS
  O.pouco = 0
  for _, id in ipairs(p.ids) do
    local preco, qtd = p.preco[id], p.qtd[id]
    local vendedor = ns.db.vendedor[id] or 0
    local _, _, _, _, _, classe = C_Item.GetItemInfoInstant(id)
    local equipavel = classe == 2 or classe == 4
    local h, n = Mediana(p.hist[id])
    local valor = vendedor
    local guia = ns.Guia.Regra(id)
    local caiu = h and not equipavel and not p.versoes[id] and preco <= h * 0.65
    if guia then
      local recebe = Liquido(ns.Guia.Alvo(guia, p.hist[id], equipavel))
      if preco * 1.25 <= recebe then valor = math.max(valor, recebe) end
    elseif caiu and guia == nil then valor = math.max(valor, math.min(Liquido(h), preco * SALTO))
    elseif caiu and vendedor <= preco then O.pouco = O.pouco + 1 end
    local uso, falta
    if h and n >= 2 and not equipavel and preco <= h * 0.8 then uso, falta = UsoDe(id, ns.InfoItem(id)) end
    -- O que NPC vende não toma a vez dos outros na conferência.
    local baratos = O.Npc(id) and npcs or baratos
    if uso and preco <= teto and valor <= preco then
      baratos[#baratos + 1] = { id = id, nota = (math.min(h, preco * SALTO) - preco) * math.min(qtd, falta, math.floor(teto / preco)), hist = p.hist[id] }
    elseif preco <= teto and valor > preco then
      local cabem = math.min(qtd, math.floor(teto / preco))
      local peso = 1
      if guia and valor > vendedor then
        cabem = math.min(cabem, guia.dia)
        -- Equipamento avulso demora mais para achar comprador, e estoque para vários dias segura o preço.
        peso = (equipavel and 0.5 or 1) * (qtd > guia.dia * 3 and 0.3 or 1)
      end
      baratos[#baratos + 1] = { id = id, nota = (valor - preco) * cabem * peso, hist = p.hist[id] }
    elseif equipavel and vendedor >= ns.Veredito.GanhoMinimo(nivel) and vendedor <= dinheiro then
      -- O scan não mostra lances. Onde a compra direta já é quase o preço do vendedor, é mais provável haver lance abaixo.
      lances[#lances + 1] = { id = id, nota = vendedor / preco, hist = p.hist[id] }
    end
  end
  local function Ordem(a, b) if a.nota ~= b.nota then return a.nota > b.nota end return a.id < b.id end
  table.sort(baratos, Ordem)
  table.sort(lances, Ordem)
  table.sort(npcs, Ordem)
  local r = {}
  -- Se o jogo só disser depois que um deles é cinza, o próximo da reserva entra no lugar.
  r.reserva = {}
  for _, c in ipairs(baratos) do
    if not Cinza(ns.InfoItem(c.id)) then
      local t = #r < maximo and r or r.reserva
      if #t >= maximo then break end
      t[#t + 1] = c
    end
  end
  O.baratos = #r
  local n = 0
  for _, c in ipairs(lances) do
    if n >= MAX_LANCES then break end
    if not Cinza(ns.InfoItem(c.id)) then r[#r + 1] = c n = n + 1 end
  end
  n = 0
  for _, c in ipairs(npcs) do
    if n >= MAX_NPC then break end
    if not Cinza(ns.InfoItem(c.id)) then r[#r + 1] = c n = n + 1 end
  end
  return r
end

-- Em lotes: o leilão pode ter milhares de itens, e o jogo não pode engasgar.
local function Carregar(p)
  if preparo ~= p then return end
  local ate = math.min(p.i + 100, #p.ids)
  for i = p.i + 1, ate do
    if not Vendedor(p.ids[i]) then p.falta[#p.falta + 1] = p.ids[i] end
  end
  p.i = ate
  if p.i < #p.ids then
    C_Timer.After(0.1, function() Carregar(p) end)
    return
  end
  if #p.falta > 0 and p.voltas < 4 then
    p.voltas = p.voltas + 1
    C_Timer.After(1.5, function()
      if preparo ~= p then return end
      local falta = {}
      for _, id in ipairs(p.falta) do if not Vendedor(id) then falta[#falta + 1] = id end end
      p.falta = falta
      Carregar(p)
    end)
    return
  end
  preparo = nil
  fila = Escolher(p)
  ns.Log(("ofertas: %d suspeitos, %d sem dados"):format(#fila, #p.falta))
  if ns.Painel.Modo() == "ofertas" then O.Conferir()
  elseif O.baratos > 0 and ns.Mercado.aberto then
    ns.Diga(("%d itens parecem baratos demais. Para conferir: aba Oportunidades de compra do painel ou /payday oportunidades."):format(O.baratos))
  end
  ns.Painel.OfertasMudou()
end

-- Chamado no fim de cada scan completo, antes de os preços novos entrarem no histórico.
local function Analisar(d, v)
  local p = { ids = {}, preco = v.preco, qtd = v.qtd, versoes = v.versoes, hist = {}, falta = {}, i = 0, voltas = 0 }
  for id in pairs(v.preco) do
    p.ids[#p.ids + 1] = id
    if d.hist and d.hist[id] then
      local h = { unpack(d.hist[id]) }
      -- Partindo do scan salvo, o preço dele não conta como "scan anterior".
      if d == v and d.histQuando and math.abs(d.histQuando - d.quando) <= 2 then h[#h] = nil end
      p.hist[id] = h
    end
  end
  table.sort(p.ids)
  fila, preparo, O.mensagem = nil, p, nil
  Envelhecer()
  return p
end

function O.AoEscanear(d, v)
  if not d.hist then
    d.hist = {}
    if d.quando then Guardar(d, d.preco) d.histQuando = nil end
  end
  local p = Analisar(d, v)
  Guardar(d, v.preco)
  Carregar(p)
end

---------------------------------------------------------------- conferência ao vivo
local function Chave(c) return C_AuctionHouse.MakeItemKey(c.id) end

local function Enviar(c, porLance)
  local s = Enum.AuctionHouseSortOrder
  local ordem = c.commodity and {} or { { sortOrder = porLance and s.Bid or s.Buyout, reverseSort = false } }
  if c.info.equipavel then C_AuctionHouse.SendSellSearchQuery(Chave(c), ordem, false)
  else C_AuctionHouse.SendSearchQuery(Chave(c), ordem, false) end
end

local function Ler(c)
  local t = {}
  if c.commodity then
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(c.id) do
      local r = C_AuctionHouse.GetCommoditySearchResultInfo(c.id, i)
      if r then t[#t + 1] = { preco = r.unitPrice, qtd = r.quantity, meu = r.containsOwnerItem or r.containsAccountItem,
        minhas = (r.numOwnerItems or 0) > 0 and r.numOwnerItems or nil, segundos = r.timeLeftSeconds } end
    end
    table.sort(t, function(a, b) return a.preco < b.preco end)
  else
    local chave, eu = Chave(c), UnitGUID("player")
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(chave) do
      local r = C_AuctionHouse.GetItemSearchResultInfo(chave, i)
      if r then
        t[#t + 1] = { id = r.auctionID, preco = r.buyoutAmount, lance = r.minBid, qtd = 1, vezes = math.max(1, r.quantity or 1), link = r.itemLink,
          nome = r.itemLink and r.itemLink:match("%[(.-)%]"), meu = r.containsOwnerItem or r.containsAccountItem,
          lanceMeu = r.bidder ~= nil and r.bidder == eu, tempo = r.timeLeft, segundos = r.timeLeftSeconds }
      end
    end
  end
  return t
end

O.Ler, O.Enviar = Ler, Enviar -- a tela de anúncios faz a mesma busca

local function Ordenar()
  local peso = { certo = 1, boa = 2, usar = 3, fraca = 4 }
  local nivel = UnitLevel("player")
  for _, o in ipairs(O.lista) do o.nota = ns.Achados.Nota(o.ganho, o.custo, nivel) end
  -- As faixas do mesmo item ficam juntas, da mais barata à mais cara, no lugar da melhor delas.
  local g = {}
  for _, o in ipairs(O.lista) do
    local k = o.grupo or o.chave
    local x = g[k]
    if not x then x = { p = peso[o.confianca], nota = o.nota } g[k] = x
    elseif peso[o.confianca] < x.p then x.p, x.nota = peso[o.confianca], o.nota
    elseif peso[o.confianca] == x.p then x.nota = math.max(x.nota, o.nota) end
  end
  table.sort(O.lista, function(a, b)
    local ka, kb = a.grupo or a.chave, b.grupo or b.chave
    if ka == kb then return (a.faixa or 1) < (b.faixa or 1) end
    local x, y = g[ka], g[kb]
    if x.p ~= y.p then return x.p < y.p end
    if x.nota ~= y.nota then return x.nota > y.nota end -- ganho em relação ao gasto
    return ka < kb
  end)
  -- Os que NPC vende contam à parte, para não tirarem os outros da lista.
  local novas, visto = { [true] = 0, [false] = 0 }, {}
  for i = 1, #O.lista do
    local o = O.lista[i]
    local k = o.grupo or o.chave
    if not o.antiga and not visto[k] then
      local npc = O.Npc(o.itemID)
      novas[npc] = novas[npc] + 1
      visto[k] = novas[npc]
    end
  end
  for i = #O.lista, 1, -1 do
    local o = O.lista[i]
    if not o.antiga and visto[o.grupo or o.chave] > MOSTRAR and not (compra and compra.o == o) then table.remove(O.lista, i) end
  end
end

local Proximo
local function Responder(b, c, calado)
  if busca ~= b or b.atual ~= c then return end
  b.atual = nil
  if c.comprei and (calado or not c.enviada) then
    -- Sem resposta, o que o jogo guarda é de antes da compra: fica a lista já descontada.
    for _, o in ipairs(O.lista) do if o.itemID == c.id then o.antiga = nil end end
    ns.Painel.OfertasMudou()
    return Proximo(b)
  end
  if c.enviada and not (compra and compra.o.itemID == c.id) then
    Limpar(c.id)
    local anuncios = Ler(c)
    local completo = ns.Mercado.Completo(c.commodity, c.id, not c.commodity and Chave(c) or nil)
    if not calado then ns.Tempo.Conferi(c.id, anuncios, c.commodity, c.info.equipavel, completo) end
    local uso, falta = UsoDe(c.id, c.info)
    local ctx = { uso = uso, falta = falta, vendedor = c.info.vendedor, hist = c.hist, nivel = UnitLevel("player"),
      teto = GetMoney(), equipavel = c.info.equipavel, dia = ns.Vendas.PorDia(c.id), guia = ns.Guia.Regra(c.id),
      varia = c.info.equipavel or select(4, ns.Mercado.Preco(c.id)) or nil }
    local achadas = c.commodity and O.AvaliarMercadoria(anuncios, ctx) or O.AvaliarItem(anuncios, ctx)
    local vale = #achadas == 0
    for _, o in ipairs(achadas) do vale = vale or O.Vale(o, GetMoney()) end
    if not vale then achadas, b.semLucro = {}, (b.semLucro or 0) + 1 end
    local maior = {}
    for _, a in ipairs(anuncios) do
      local nome = c.info.equipavel and a.nome or ""
      if a.preco and a.preco > 0 then maior[nome] = math.max(maior[nome] or 0, a.preco) end
    end
    local mais = not completo or nil
    local vez = {}
    for _, o in ipairs(achadas) do
      o.maior, o.mais = maior[c.info.equipavel and (o.link or ""):match("%[(.-)%]") or ""], mais
      vez[o.tipo] = (vez[o.tipo] or 0) + 1
      o.faixa, o.grupo = vez[o.tipo], "oferta:" .. c.id .. ":" .. o.tipo
      o.itemID, o.info, o.vendedor, o.commodity, o.total = c.id, c.info, c.info.vendedor, c.commodity, 1
      o.link = o.link or c.info.link
      o.chave = o.grupo .. (o.faixa > 1 and ":" .. o.faixa or "")
      o.visto = time()
      -- No equipamento, o bônus muda o preço: a média do item não diz nada.
      o.varia = c.info.equipavel or select(4, ns.Mercado.Preco(c.id)) or nil
      o.normal, o.vistos = Mediana(c.hist)
      O.Sugerir(o, GetMoney())
      O.lista[#O.lista + 1] = o
    end
    if #achadas > 0 then Ordenar() end
  end
  ns.Painel.OfertasMudou()
  Proximo(b)
end

function Proximo(b)
  if busca ~= b then return end
  local c = table.remove(b.fila, 1)
  if not c then
    busca = nil
    Limpar()
    O.Salvar()
    if #O.lista == 0 then O.mensagem = b.semLucro and ("Nada dá lucro agora com o seu ouro. %s: sobraria muito à venda por preço parecido, e o lucro não aparece vendendo já."):format(b.semLucro == 1 and "1 item barato ficou de fora" or b.semLucro .. " itens baratos ficaram de fora")
      or "Nenhuma oportunidade agora para o seu dinheiro. Quanto mais scans em horários diferentes, melhor eu conheço os preços." end
    ns.Log("ofertas: " .. #O.lista)
    ns.Painel.OfertasMudou()
    return
  end
  b.feitos, b.atual = b.feitos + 1, c
  local function Tentar(vez)
    if busca ~= b or b.atual ~= c then return end
    c.info = c.info or ns.InfoItem(c.id)
    local k = C_AuctionHouse.GetItemKeyInfo(Chave(c))
    if not c.info or not k then
      if vez >= 6 then return Responder(b, c) end
      C_Timer.After(0.5, function() Tentar(vez + 1) end)
      return
    end
    if Cinza(c.info) then
      Limpar(c.id)
      local outro = table.remove(b.reserva, 1)
      if outro then b.fila[#b.fila + 1] = outro else b.total = b.total - 1 end
      b.feitos, b.atual = b.feitos - 1, nil
      return Proximo(b)
    end
    c.commodity = k.isCommodity
    ns.Mercado.QuandoLivre("ofertas", function()
      if busca ~= b or b.atual ~= c then return end
      c.enviada = true
      Enviar(c)
    end)
    C_Timer.After(8, function() Responder(b, c, true) end)
  end
  Tentar(1)
end

function O.Conferir()
  if busca or not fila or not ns.Mercado.aberto then return end
  -- O que já está na tela é conferido primeiro.
  local antes, primeiro, resto = {}, {}, {}
  for _, o in ipairs(O.lista) do antes[o.itemID] = true end
  for _, c in ipairs(fila) do
    local t = antes[c.id] and primeiro or resto
    t[#t + 1] = c
  end
  for _, c in ipairs(resto) do primeiro[#primeiro + 1] = c end
  local b = { fila = primeiro, reserva = fila.reserva, feitos = 0, total = #primeiro }
  Envelhecer()
  ns.Tempo.Recomecar()
  busca, fila, O.mensagem, O.quando = b, nil, nil, time()
  Proximo(b)
end

-- Chamado ao entrar na tela e pelo botão de escanear.
function O.Procurar(forcar)
  O.Abrir()
  if O.Comprando() or busca or preparo or ns.Mercado.Varrendo() then return end
  if fila then return O.Conferir() end
  if pausada and not forcar then
    busca, pausada = pausada, nil
    return Proximo(busca)
  end
  if not forcar and O.quando then return end
  -- Scan recente salvo, mesmo de antes do /reload: parte dele. Cada oportunidade é conferida ao vivo de qualquer jeito.
  local d = ns.Mercado.Dados()
  if not forcar and d.quando and time() - d.quando < SCAN_SERVE then return Carregar(Analisar(d, d)) end
  ns.Mercado.Escanear()
end

function O.Situacao()
  local v = ns.Mercado.Varrendo()
  if v then return ("escaneando... %d itens"):format(v.itens) end
  if preparo then return "comparando os preços..." end
  if busca then return ("conferindo %d de %d"):format(busca.feitos, busca.total) end
  return O.quando and ("conferi " .. ns.Idade(O.quando)) or ""
end
-- A frase embaixo das abas enquanto há preço antigo na tela.
function O.Frase()
  local velho
  for _, o in ipairs(O.lista) do if o.antiga and (not velho or o.visto < velho) then velho = o.visto end end
  if not velho then return nil end
  local lista = "Lista salva " .. ns.Idade(velho) .. "."
  if not O.Ocupado() then return lista .. " Escaneie para atualizar." end
  return lista .. " Buscando atualização: " .. O.Situacao() .. "."
end
function O.Ocupado() return busca ~= nil or preparo ~= nil or ns.Mercado.Varrendo() ~= nil end

---------------------------------------------------------------- compra
-- compra = { o, qtd, custo, fase = "conferindo" | "pronta" | "enviada", em }
function O.Comprando() return compra and compra.fase == "enviada" end
function O.Armada() return compra ~= nil and compra.fase ~= "enviada" end

function O.Cancelar()
  if not compra or compra.fase == "enviada" then return end
  if compra.o.commodity then C_AuctionHouse.CancelCommoditiesPurchase() end
  compra = nil
  ns.Mercado.SoltarVez("compra")
end

local function Tirar(o)
  for i, x in ipairs(O.lista) do
    if x == o then table.remove(O.lista, i) return end
  end
end
local function Fim(texto, tirar)
  local o = compra and compra.o
  compra = nil
  ns.Mercado.SoltarVez("compra")
  if tirar and o then Tirar(o) end
  ns.Log("compra: " .. texto)
  if not ns.Painel.quadro:IsShown() then ns.Diga(texto) end
  ns.Painel.OfertasMudou(texto)
end

-- O dinheiro mudou: refaz as sugestões e tira o item que não dá mais lucro com ele.
function Caber()
  if #O.lista == 0 then return end
  local fica, limite, minimo = {}, GetMoney(), ns.Veredito.GanhoMinimo(UnitLevel("player"))
  -- Item que dá lucro com o ouro de agora, vendendo já: ficam todas as faixas dele.
  local cabe = {}
  for _, o in ipairs(O.lista) do
    if O.Vale(o, limite) then cabe[o.grupo or o.chave] = true end
  end
  for _, o in ipairs(O.lista) do
    if compra and compra.o == o then
      fica[#fica + 1] = o
    elseif not cabe[o.grupo or o.chave] then -- sai
    elseif o.niveis and not o.revenda then
      local q = o.max
      while q > 0 and O.Custo(o.niveis, q) > limite do q = q - 1 end
      if q > 0 and o.unidade * q - O.Custo(o.niveis, q) >= minimo then
        o.max = q
        if o.qtd > q then Levar(o, q) end
        O.Sugerir(o, limite)
        fica[#fica + 1] = o
      end
    else
      if not o.niveis and o.tipo == "comprar" and o.revenda then o.sobra = SobraItem(o, limite) end
      O.Sugerir(o, limite)
      fica[#fica + 1] = o
    end
  end
  O.lista = fica
end
ns.Ouvir("PLAYER_MONEY", function()
  if #O.lista == 0 then return end
  Caber()
  ns.Painel.OfertasMudou()
end)

-- Preço antigo não vai para a compra: passa o item para a frente da conferência.
local function Adiantar(o)
  if not busca then
    O.Procurar()
    return "Este preço é antigo. Estou buscando a atualização; aperte de novo quando terminar."
  end
  if not (busca.atual and busca.atual.id == o.itemID) then
    local c
    for i, x in ipairs(busca.fila) do if x.id == o.itemID then c = table.remove(busca.fila, i) break end end
    if not c then
      local h = ns.Mercado.Dados().hist
      c = { id = o.itemID, hist = h and h[o.itemID] }
      busca.total = busca.total + 1
    end
    table.insert(busca.fila, 1, c)
  end
  return "Este preço é antigo. Vou conferir este item agora; aperte de novo em instantes."
end

-- O jogo confirmou a compra: o que foi comprado sai da lista na hora. Cada faixa conta também as
-- mais baratas, e o jogo vende primeiro as mais baratas; por isso desconto de todas as linhas do item.
local function Descontar(o, q)
  local fica, vez = {}, {}
  for _, x in ipairs(O.lista) do
    local sai = false
    if x.itemID == o.itemID then
      if o.niveis and x.niveis then
        local niveis, falta = {}, q
        for _, l in ipairs(x.niveis) do
          local n = math.min(falta, l.qtd)
          falta = falta - n
          if l.qtd > n then niveis[#niveis + 1] = { preco = l.preco, qtd = l.qtd - n } end
        end
        x.niveis, x.max, x.escolhida = niveis, x.max - q, nil
        sai = x.max <= 0
        if not sai then O.Sugerir(x, GetMoney()) end
      elseif x == o then
        x.disponiveis, x.iguais = (x.disponiveis or 1) - 1, math.max(0, (x.iguais or 0) - 1)
        sai = x.disponiveis <= 0
      elseif o.custo <= x.custo * 1.05 and (not o.info.equipavel or x.link == o.link) then
        x.iguais = math.max(0, (x.iguais or 0) - 1)
      end
    end
    if not sai then fica[#fica + 1] = x end
  end
  for _, x in ipairs(fica) do
    if x.itemID == o.itemID then
      if not o.niveis and o.disponiveis <= 0 then x.minimo = nil end -- era o mais barato
      if x.grupo then
        vez[x.grupo] = (vez[x.grupo] or 0) + 1
        x.faixa = vez[x.grupo]
        x.chave = x.grupo .. (x.faixa > 1 and ":" .. x.faixa or "")
        if x.niveis then O.Sugerir(x, GetMoney()) end -- a primeira linha vem com a sugestão
      end
    end
  end
  O.lista = fica
  O.Salvar()
end

-- Depois de uma compra, confiro ao vivo só aquele item: outra pessoa também pode ter comprado.
local function Reverificar(id)
  if not ns.Mercado.aberto or ns.Painel.Modo() ~= "ofertas" or not ns.Painel.quadro:IsShown() then return end
  for _, o in ipairs(O.lista) do if o.itemID == id then o.antiga = true end end
  local h = ns.Mercado.Dados().hist
  local c = { id = id, hist = h and h[id], comprei = true }
  if busca then
    table.insert(busca.fila, 1, c)
    busca.total = busca.total + 1
  else
    busca = { fila = { c }, feitos = 0, total = 1, reserva = {} }
    Proximo(busca)
  end
end

local SUMIU = "Já foi vendido ou o preço mudou. Tirei da lista."

local function Reconferir()
  local x = compra
  if not x or x.fase ~= "conferindo" or not x.pedida or x.o.commodity then return end
  for _, a in ipairs(Ler(x.busca)) do
    local valor = x.o.tipo == "lance" and a.lance or a.preco
    -- Se aquele anúncio saiu mas há outro igual pelo mesmo preço, serve.
    local igual = x.o.tipo == "comprar" and not a.meu and a.link == x.o.link
    if (a.id == x.o.leilao or igual) and valor == x.custo and not a.lanceMeu then
      x.o.leilao = a.id
      x.fase, x.em = "pronta", GetTime()
      ns.Painel.OfertasMudou()
      return
    end
  end
  Fim(SUMIU, true)
end

function O.Confirmar(o)
  if not o or O.Comprando() then return nil end
  if ns.Mercado.Varrendo() then return "Espere o scan terminar." end
  if compra and compra.o ~= o then O.Cancelar() end
  if o.antiga and not compra then return Adiantar(o) end
  if not C_AuctionHouse.IsThrottledMessageSystemReady() and not (compra and compra.fase == "conferindo") then
    return "O leilão está ocupado. Aperte de novo em instantes."
  end
  local x = compra
  if not x then -- 1º aperto: confere o preço de novo, sem gastar nada
    if o.custo > GetMoney() then return "Falta dinheiro para esta compra." end
    x = { o = o, qtd = o.qtd, custo = o.custo, fase = "conferindo", busca = { id = o.itemID, info = o.info, commodity = o.commodity } }
    compra = x
    if o.commodity then
      -- O servidor responde com o preço garantido por alguns segundos.
      C_AuctionHouse.StartCommoditiesPurchase(o.itemID, o.qtd, math.ceil(o.custo / o.qtd))
    else
      ns.Mercado.QuandoLivre("compra", function()
        if compra ~= x then return end
        x.pedida = true
        Enviar(x.busca, o.tipo == "lance")
      end)
    end
    C_Timer.After(10, function()
      if compra == x and x.fase == "conferindo" then
        O.Cancelar()
        ns.Painel.OfertasMudou("O leilão não respondeu. Nada foi comprado.")
      end
    end)
    return nil
  end
  if x.fase == "conferindo" then return "Conferindo o preço. Aperte de novo em instantes." end
  if GetTime() - x.em < 0.4 then return nil end -- toque duplo sem querer
  if x.custo > GetMoney() then O.Cancelar() return "Falta dinheiro para esta compra." end
  if o.commodity and C_AuctionHouse.GetQuoteDurationRemaining() <= 0 then
    O.Cancelar()
    return "O preço garantido venceu. Aperte de novo para conferir."
  end
  x.fase = "enviada"
  ns.Log(("%s: item %d x%d por %d"):format(o.tipo, o.itemID, x.qtd, x.custo))
  if o.commodity then C_AuctionHouse.ConfirmCommoditiesPurchase(o.itemID, x.qtd)
  else C_AuctionHouse.PlaceBid(o.leilao, x.custo) end
  C_Timer.After(12, function()
    if compra == x then
      Fim("O leilão não respondeu. Veja o seu dinheiro, o correio e a aba de lances antes de repetir.", true)
    end
  end)
  return nil
end

function O.Quantidade(o, sinal)
  if not o or O.Comprando() then return end
  if o.max <= 1 then return "Este item sai um por vez." end
  O.Cancelar()
  local passo = o.max > 20 and 5 or 1
  local q = math.max(1, math.min(o.max, o.qtd + sinal * passo))
  -- Para na sugestão ao passar por ela; o próximo aperto segue.
  if (o.qtd - o.sugerido) * (q - o.sugerido) < 0 and o.sugerido > 0 then q = o.sugerido end
  o.escolhida = true
  Levar(o, q)
end

function O.Parar()
  O.Cancelar()
  busca, preparo, pausada = nil, nil, nil
  ns.Mercado.SoltarVez("ofertas")
end
function O.Fechou()
  O.Parar()
  if #O.lista > 0 then O.Salvar() end
  compra, fila, O.quando, O.lista, abriu = nil, nil, nil, {}, nil
end
-- Sair da tela pausa a conferência; voltar continua de onde parou.
function O.Pausar()
  O.Cancelar()
  if busca then
    local c = busca.atual
    if c then
      table.insert(busca.fila, 1, { id = c.id, hist = c.hist })
      busca.atual, busca.feitos = nil, busca.feitos - 1
    end
    pausada, busca = busca, nil
    ns.Mercado.SoltarVez("ofertas")
  end
end

---------------------------------------------------------------- respostas do jogo
ns.Ouvir("COMMODITY_SEARCH_RESULTS_UPDATED", function(itemID)
  local c = busca and busca.atual
  if c and c.enviada and c.commodity and c.id == itemID then Responder(busca, c) end
end)
ns.Ouvir("ITEM_SEARCH_RESULTS_UPDATED", function(itemKey)
  if not itemKey then return end
  if compra and compra.o.itemID == itemKey.itemID then Reconferir() end
  local c = busca and busca.atual
  if c and c.enviada and not c.commodity and c.id == itemKey.itemID then Responder(busca, c) end
end)
ns.Ouvir("COMMODITY_PRICE_UPDATED", function(_, total)
  local x = compra
  if not x or not x.o.commodity or x.fase ~= "conferindo" then return end
  if total > x.custo then
    C_AuctionHouse.CancelCommoditiesPurchase()
    Fim(SUMIU, true)
    return
  end
  x.custo, x.fase, x.em = total, "pronta", GetTime()
  ns.Painel.OfertasMudou()
end)
ns.Ouvir("COMMODITY_PRICE_UNAVAILABLE", function()
  if compra and compra.o.commodity and compra.fase ~= "enviada" then Fim(SUMIU, true) end
end)
local function Comprado()
  local x = compra
  Descontar(x.o, x.qtd)
  Fim(("Comprado: %dx %s por %s. Chega pelo correio."):format(x.qtd, x.o.info.nome, ns.Dinheiro(x.custo)), false)
  ns.Compras.Gastar(x.o.itemID, x.o.info.nome, x.qtd, x.custo, time())
  ns.Compras.Registrar(x.o.itemID, x.qtd, x.custo, time())
  ns.Tempo.Comprei(x.o.itemID)
  Reverificar(x.o.itemID)
end
ns.Ouvir("COMMODITY_PURCHASE_SUCCEEDED", function() if O.Comprando() and compra.o.commodity then Comprado() end end)
ns.Ouvir("COMMODITY_PURCHASE_FAILED", function()
  if O.Comprando() and compra.o.commodity then Fim("A compra falhou. Nada foi gasto.", true) end
end)
ns.Ouvir("AUCTION_HOUSE_PURCHASE_COMPLETED", function(leilao)
  if O.Comprando() and not compra.o.commodity and compra.o.leilao == leilao then Comprado() end
end)
local function LanceDado()
  if not O.Comprando() or compra.o.tipo ~= "lance" then return end
  Fim(("Lance dado: %s por %s. Se cobrirem, o dinheiro volta pelo correio."):format(compra.o.info.nome, ns.Dinheiro(compra.custo)), true)
end
ns.Ouvir("BID_ADDED", LanceDado)
ns.Ouvir("AUCTION_HOUSE_SHOW_NOTIFICATION", function(n)
  if n == Enum.AuctionHouseNotification.BidPlaced then LanceDado() end
end)
ns.Ouvir("AUCTION_HOUSE_SHOW_ERROR", function(erro)
  if not compra then return end
  local texto = AuctionHouseUtil and AuctionHouseUtil.GetErrorText and AuctionHouseUtil.GetErrorText(erro)
  Fim("O leilão recusou: " .. (texto or ("erro " .. tostring(erro))), false)
end)

---------------------------------------------------------------- textos
O.COR = { certo = { 0.35, 0.85, 0.35 }, boa = { 0.60, 0.80, 0.30 }, usar = { 0.40, 0.70, 1.00 }, fraca = { 1.00, 0.70, 0.30 } }

local function Tempo(o)
  local s = o.segundos
  if not s and o.tempo then _, s = C_AuctionHouse.GetTimeLeftBandInfo(o.tempo) end
  if not s then return "" end
  if s < 3600 then return (" Termina em até %d min."):format(math.max(1, math.ceil(s / 60))) end
  return (" Termina em até %d h."):format(math.ceil(s / 3600))
end

-- Preço médio de cada um: o do meio entre os scans ou, enquanto faltam scans, a média dos anúncios
-- de agora. O segundo valor diz qual dos dois; nil = ainda não sei, ou o item varia.
local function Medio(o)
  if o.varia then return end
  if (o.vistos or 0) >= SCANS_MEDIO then return o.normal, "scans" end
  return o.media, o.media and "hoje"
end

-- O anúncio mais barato: é por ele que o jogo começa a compra.
local function Menor(o) return o.niveis and o.niveis[1] and o.niveis[1].preco or o.custo / o.qtd end

-- Preço da linha. O jogo vende do mais barato ao mais caro: passando do primeiro, é "até" quanto vai.
local function Cada(o)
  local ate, falta = Menor(o), o.qtd
  for _, l in ipairs(o.niveis or {}) do
    if falta <= 0 then break end
    ate, falta = l.preco, falta - l.qtd
  end
  return (ate > Menor(o) and "até " or "") .. ns.Dinheiro(ate)
end

-- O que vem antes do nome: quantos a linha compra. Item avulso sai um por vez.
function O.Quantos(o)
  if (o.disponiveis or 1) > 1 then return "1 de " .. o.disponiveis .. ": " end
  return o.qtd > 1 and o.qtd .. "x " or ""
end

-- De onde sai o total: "67 a 6c, 61 a 7c". Só quando a compra passa por mais de um preço.
local MOSTRA_FAIXAS = 6
function O.Faixas(o)
  if not o.niveis or not o.niveis[2] or o.qtd <= o.niveis[1].qtd then return nil end
  local t, falta = {}, o.qtd
  for i, l in ipairs(o.niveis) do
    if falta <= 0 then break end
    if i > MOSTRA_FAIXAS then
      t[#t + 1] = ("mais %d a partir de %s"):format(falta, ns.Dinheiro(l.preco))
      break
    end
    local n = math.min(falta, l.qtd)
    t[#t + 1], falta = ("%d a %s"):format(n, ns.Dinheiro(l.preco)), falta - n
  end
  return "O jogo vende do mais barato ao mais caro, então leva: " .. table.concat(t, ", ") .. "."
end

-- Colunas da lista: preço, total que paga, média, por quanto vender e total que recebe
-- vendendo tudo (já sem a taxa do leilão), e quantos saem por dia.
function O.Valores(o)
  local usar, medio = o.confianca == "usar", Medio(o)
  local paga, dia = ns.Dinheiro(o.custo), ns.Vendas.PorDia(o.itemID)
  if o.custo > GetMoney() then paga = "|cffff6060" .. paga .. "|r" end
  return { Cada(o), paga, medio and ns.Dinheiro(medio) or o.varia and "varia" or "não sei",
    usar and "é para usar" or ns.Dinheiro(o.confianca == "certo" and o.vendedor or o.revenda), usar and "" or ns.Dinheiro(o.custo + o.ganho),
    dia and "~" .. ns.Vendas.Numero(dia) .. "/dia" or "não sei" }
end

-- Só o que o vendedor paga é certo; o resto é estimativa, marcada com "~".
function O.Rotulo(o)
  -- Lance pode ser coberto: mesmo com o vendedor pagando mais, não é certo.
  if o.ganho < 0 then return "|cffff6060PERDE ~" .. ns.Dinheiro(-o.ganho) .. "|r" end
  return (o.tipo == "lance" and "LANCE " or "") .. (o.confianca == "certo" and (o.tipo == "lance" and "+" or "CERTO +") or o.confianca == "usar" and "USAR ~" or "~") .. ns.Dinheiro(o.ganho)
end

local HORAS = { 2, 8, 24 }
-- O menor preço de venda que cobre a compra e a taxa do leilão.
function O.SemPerder(custo, qtd)
  local p = math.max(1, math.floor(custo / qtd))
  while Liquido(p) * qtd < custo do p = p + 1 end
  return p
end
-- O jogo só calcula sem ter o item na bolsa quando ele é mercadoria empilhável.
function O.Deposito(o)
  if not o.commodity or not ns.Mercado.aberto then return nil end
  return C_AuctionHouse.CalculateCommodityDeposit(o.itemID, ns.db.opcoes.duracao, o.qtd)
end

function O.Detalhe(o)
  local t = { o.link }
  if o.tipo == "lance" then
    t[2] = ("Lance: %s.%s Só ganha se ninguém cobrir."):format(ns.Dinheiro(o.custo), Tempo(o))
  else
    t[2] = ("Comprar %d por %s no total.%s"):format(o.qtd, ns.Dinheiro(o.custo), o.max > 1 and " Máximo: " .. o.max .. "." or "")
  end
  local faixas = O.Faixas(o)
  if faixas then t[2] = t[2] .. "\n" .. faixas end
  if o.gastar then
    local dica = ("Sugestão: gastar até %s aqui (%d%% do seu ouro)"):format(ns.Dinheiro(o.gastar), PARTE[o.confianca] * 100)
    if o.revenda and o.niveis and o.sugerido == 0 then dica = dica .. ". Só isso não dá lucro: os baratos que sobram vendem antes."
    elseif o.max > 1 and o.sugerido > 0 then dica = dica .. (", ou %d un."):format(o.sugerido) else dica = dica .. "." end
    if o.custo > o.gastar then dica = "|cffffb060" .. dica .. " Você está acima; a escolha é sua.|r" end
    t[2] = t[2] .. "\n" .. dica
  end
  if o.confianca == "certo" then
    t[3] = ("%s: %s. O vendedor paga %s cada, então não depende de revender."):format(o.tipo == "lance" and "Lucro, se ganhar o lance" or "Lucro certo", ns.Dinheiro(o.ganho), ns.Dinheiro(o.vendedor))
  elseif o.confianca == "usar" then
    t[3] = ("Para usar em %s. Economia: %s sobre o preço normal, de %s cada (%d scans)."):format(o.uso, ns.Dinheiro(o.ganho), ns.Dinheiro(o.unidade), o.scans)
  else
    t[3] = o.ganho < 0 and ("|cffff6060Prejuízo estimado: %s, vendendo agora a %s cada, já sem a taxa.|r"):format(ns.Dinheiro(-o.ganho), ns.Dinheiro(o.revenda))
      or ("Lucro estimado: %s, se você vender tudo agora a %s cada, já sem a taxa. Não é garantido."):format(ns.Dinheiro(o.ganho), ns.Dinheiro(o.revenda))
    t[3] = t[3] .. (" Para não perder, venda a partir de %s cada."):format(ns.Dinheiro(O.SemPerder(o.custo, o.qtd)))
    local deposito = O.Deposito(o)
    t[3] = t[3] .. "\n" .. (deposito and ("Depósito para anunciar por %d horas: %s. Volta se vender; se não vender, você perde."):format(HORAS[ns.db.opcoes.duracao], ns.Dinheiro(deposito))
      or "O depósito não está na conta: não sei o valor antes de você ter o item. Ele volta se vender.")
    local base = ("%d outros anúncios e %d scans anteriores"):format(o.outros or 0, o.scans or 0)
    if (o.fora or 0) > 0 then base = base .. (", sem contar %d fora da curva"):format(o.fora) end
    t[4] = o.confianca == "boa" and ("Base: " .. base .. ".") or ("|cffffb060Base fraca: só " .. base .. ". Pode não vender por isso.|r")
    local g = o.guia
    if g then
      t[4] = ("Na região, vende em média por %s, cerca de %s por dia, e %s dos anúncios vendem."):format(ns.Dinheiro(g.venda), ns.Vendas.Numero(g.dia), ns.Guia.Taxa(g))
      if o.varia then t[4] = t[4] .. " |cffffb060Essa média mistura bônus diferentes.|r"
      elseif (o.outros or 0) < 3 then t[4] = t[4] .. (" |cffffb060Aqui há só %d outros anúncios para comparar.|r"):format(o.outros or 0) end
      local n = PorVez(o)
      if o.qtd > n then t[4] = t[4] .. (" |cffffb060Você está levando mais que a venda estimada de um dia (%s).|r"):format(ns.Milhar(n))
      elseif o.max > n then t[4] = t[4] .. (" Não sugiro mais de %s: é a venda estimada de um dia."):format(ns.Milhar(n)) end
    end
  end
  local loja, atrapalha, quantos, limitado = Loja(o)
  local quem = quantos and (quantos == 1 and "1 vendedor do jogo (NPC) vende" or quantos .. " vendedores do jogo (NPC) vendem")
  if limitado then
    t[#t + 1] = ("Um vendedor do jogo (NPC) vende por %s cada, em quantidade fixa: lá acaba."):format(ns.Dinheiro(loja))
  elseif quantos and atrapalha then
    t[#t + 1] = "|cffffb060" .. quem .. " este item. Não sei o preço nem se a quantidade é fixa: se lá for barato, dificilmente alguém paga mais no leilão.|r"
  elseif loja then
    local frase = ("Um vendedor do jogo (NPC) vende por %s cada"):format(ns.Dinheiro(loja))
    if not atrapalha then t[#t + 1] = frase .. "."
    elseif o.confianca == "usar" then t[#t + 1] = "|cffffb060" .. frase .. ": lá sai igual ou mais barato.|r"
    else t[#t + 1] = "|cffffb060" .. frase .. ": dificilmente alguém paga mais que isso no leilão.|r" end
  end
  local parte = o.revendaFinal and o.max - o.qtd or 0
  if (o.sobra or 0) > 0 then t[#t + 1] = ("Ainda sobram %d baratos: espere acabarem para revender."):format(o.sobra) end
  if parte > 0 and o.revenda < o.revendaFinal then
    t[#t + 1] = ("Levando só %s, sobram %s baratos, que vendem antes: para vender agora, o preço fica abaixo deles."):format(ns.Milhar(o.qtd), ns.Milhar(parte))
  end
  local naFrente = o.revenda and (parte == 0 or o.revenda == o.revendaFinal) and (o.frente or 0) + parte or 0
  if naFrente > 0 then t[#t + 1] = ("Nesse preço, %s ficam mais baratas na sua frente. São poucas perto do que vem depois."):format(ns.Milhar(naFrente)) end
  local dia = o.revenda and ns.Vendas.PorDia(o.itemID)
  if dia and not o.guia and o.qtd > dia then t[#t + 1] = "A saída estimada é menor que isso por dia: pode demorar para vender tudo." end
  if o.custo > GetMoney() then
    local q = o.niveis and o.qtd or 0
    while q > 0 and O.Custo(o.niveis, q) > GetMoney() do q = q - 1 end
    t[#t + 1] = ("|cffff6060Passa do seu ouro: faltam %s.%s|r"):format(ns.Dinheiro(o.custo - GetMoney()), q > 0 and " Hoje você compra até " .. q .. "." or "")
  elseif o.revenda and o.custo > GetMoney() * 0.9 then t[#t + 1] = "|cffffb060Leva quase todo o seu ouro, e anunciar cobra depósito.|r" end
  if o.uso and o.confianca ~= "usar" then t[#t + 1] = "Sua profissão também usa: " .. o.uso .. "." end
  t[#t + 1] = ns.Compras.Frase(o.itemID)
  if (o.iguais or 0) > 0 then t[#t + 1] = ("Há mais %d por preço parecido ou menor: eles competem com a sua revenda.%s"):format(o.iguais, o.revenda and not o.sobra and " Para vender por esse preço, compre todos." or "") end
  return table.concat(t, "\n")
end

-- O preço da oportunidade ao lado do normal e do quanto sai, para decidir se compra.
function O.Cartao(o)
  local nome, frase = O.Detalhe(o):match("^([^\n]*)\n?(.*)$")
  local cada, laranja = Menor(o), { 1, 0.70, 0.30 }
  local c = { nome = nome, frase = frase, selo = O.Rotulo(o), cor = O.COR[o.confianca] }
  local n = o.vistos or 0
  local media, de = Medio(o)
  local medio, hoje = de == "scans" and media, de == "hoje" and media
  local dia = ns.Vendas.PorDia(o.itemID)
  local revende = o.confianca == "certo" and { "O vendedor paga, cada", ns.Dinheiro(o.vendedor) }
    or o.confianca == "usar" and { "Revender por, cada", "é para usar" } or { "Revender por, cada", ns.Dinheiro(o.revenda) }
  c.quadros = {
    { o.tipo == "lance" and "Lance de agora" or not o.niveis and (o.faixa or 1) > 1 and "Preço deste" or "Menor preço agora, cada", ns.Dinheiro(cada), medio and (cada < medio and { 0.45, 0.90, 0.45 } or { 1, 0.4, 0.4 }) or nil },
    medio and { "Preço médio, cada", ns.Dinheiro(medio) } or hoje and { "Preço médio hoje, cada", ns.Dinheiro(hoje) } or { "Preço médio, cada", o.varia and "varia" or "ainda não sei", laranja },
    dia and { "Saída estimada", "~" .. ns.Vendas.Numero(dia) .. " por dia" } or { "Saída estimada", "ainda não sei", laranja },
    revende,
  }
  if o.guia then
    c.quadros[5] = { "Venda média na região", ns.Dinheiro(o.guia.venda) }
    c.quadros[6] = { "Vendas por dia na região", ns.Guia.Vendas(o.guia) }
  end
  local t = {}
  if medio then t[1] = ("Preço médio: o do meio entre %d scans. São preços anunciados, não vendas."):format(n)
  elseif o.varia then t[1] = "Este item tem versões com bônus diferentes, então não há um preço médio."
  elseif hoje then t[1] = ("Preço médio de hoje: %d outros anúncios, sem os fora da curva. Fica mais confiável com %d scans com 3 h entre eles; tenho %d."):format(o.outros, SCANS_MEDIO, n)
  else t[1] = ("Para o preço médio, preciso de %d scans com 3 h entre eles. Tenho %d."):format(SCANS_MEDIO, n) end
  t[2] = ns.Tempo.Frase(o.itemID) or dia and "Saída: o que sumiu entre scans; pode ter vendido, vencido ou sido cancelado." or "Saída estimada: preciso de mais scans em horários diferentes."
  if o.maior then table.insert(t, 1, ("Maior preço agora, cada: %s%s."):format(ns.Dinheiro(o.maior), o.mais and " ou mais" or "")) end
  c.nota = table.concat(t, " ")
  if o.guia or o.revenda and ns.Guia.Aviso() then c.nota = c.nota .. "\n" .. ns.Guia.Fonte() end
  if o.antiga then c.nota = "|cffffb060Preços de " .. ns.Idade(o.visto) .. ". Confiro de novo antes de comprar.|r\n" .. c.nota end
  return c
end

function O.Aviso()
  local x = compra
  if not x then return nil end
  if x.fase == "conferindo" then return "Conferindo o preço de novo..." end
  if x.fase == "enviada" then return x.o.tipo == "lance" and "Enviando o lance..." or "Comprando..." end
  if x.o.tipo == "lance" then
    return ("|cff60e060Confirmar: lance de %s em %s?|r O dinheiro sai agora. Aperte de novo."):format(ns.Dinheiro(x.custo), x.o.info.nome)
  end
  return ("|cff60e060Confirmar: comprar %dx %s por %s no total?|r Aperte de novo."):format(x.qtd, x.o.info.nome, ns.Dinheiro(x.custo))
end

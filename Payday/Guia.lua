-- Guia do que vende de verdade, pelos dados públicos do TradeSkillMaster (TSM).
-- O addon não acessa a internet: o atualizar_guia.py baixa os dados e grava o addon Payday_Dados,
-- que só preenche a tabela global PaydayGuiaDados. Os números são da região toda, não do servidor.
local _, ns = ...
local U = {}
ns.Guia = U

-- "Vende com frequência": o mínimo para uma oportunidade de revenda e para a lista Vale ficar de olho.
local MIN_TAXA, MIN_DIA, OLHO_DIA = 0.30, 5, 20
local VELHO = 3 * 86400 -- o TSM atualiza a região uma vez por dia
local MARGEM = 1.25 -- a mesma sobra mínima das Oportunidades
local PARTE = 0.25 -- o máximo do ouro que sugiro pôr em cada item
local MOSTRAR, OLHAR = 20, 60
local REGIAO = { us = "EUA", eu = "Europa" }
U.CREDITO = "Pricing data from TradeSkillMaster, tradeskillmaster.com."

local function Dados()
  local d = rawget(_G, "PaydayGuiaDados")
  if type(d) == "table" and type(d.itens) == "table" and type(d.quando) == "number" then return d end
end
function U.Tem() return Dados() ~= nil end
function U.Regiao() local d = Dados() return d and (REGIAO[d.regiao] or d.regiao) or "?" end
function U.Data() local d = Dados() return d and date("%d/%m", d.quando) or "?" end

-- O que o TSM diz do item, se ele vende com frequência. false = vende pouco, ou o TSM não conhece;
-- nil = não tenho os dados. O preço é o menor entre a venda média e o valor de mercado: a venda média
-- demora a acompanhar quando o preço cai.
function U.Regra(id, minimo)
  local d = Dados()
  if not d then return nil end
  local x = d.itens[id]
  if not x then return false end
  local venda, mercado, taxa, dia = x[1], x[2], x[3], x[4]
  if venda <= 0 or taxa < MIN_TAXA or dia < (minimo or MIN_DIA) then return false end
  return { preco = mercado > 0 and math.min(venda, mercado) or venda, venda = venda, taxa = taxa, dia = dia }
end

-- Por quanto conto vender: o do TSM ou, se for menor, o que os meus scans viram neste leilão.
function U.Alvo(g, hist, equipavel)
  local h = not equipavel and ns.Ofertas.Mediana(hist) or nil
  return h and math.min(h, g.preco) or g.preco
end

-- Sem o arquivo, ou com ele velho, a tela avisa.
function U.Aviso()
  local d = Dados()
  if not d then return "|cffffb060Sem os dados de venda do TSM: não sei o que vende de verdade.|r" end
  if time() - d.quando > VELHO then return "|cffffb060Dados de venda do TSM de " .. ns.Idade(d.quando) .. ". Rode o atualizador e dê /reload.|r" end
end
function U.Fonte()
  if not U.Tem() then return U.Aviso() end
  return ("%sVendas: média da região (%s), não do seu servidor, com dados de %s. %s"):format(U.Aviso() and U.Aviso() .. " " or "", U.Regiao(), U.Data(), U.CREDITO)
end
function U.Vendas(g) return "~" .. ns.Vendas.Numero(g.dia) end
function U.Taxa(g) return math.floor(g.taxa * 100 + 0.5) .. "%" end

---------------------------------------------------------------- lista Vale ficar de olho
U.ROTULO = { barato = { "PARECE BARATO", 0.35, 0.85, 0.35 }, espere = { "ESPERE BAIXAR", 1.00, 0.70, 0.30 }, scan = { "FALTA ESCANEAR", 0.60, 0.60, 0.60 } }
function U.Lista()
  local d = Dados()
  if not d then return {} end
  local m, limite, minimo = ns.Mercado.Dados(), GetMoney() * PARTE, ns.Veredito.GanhoMinimo(UnitLevel("player"))
  local t = {}
  for id in pairs(d.itens) do
    local g = U.Regra(id, OLHO_DIA)
    -- Com scan, só entra o que existe no leilão dele.
    if g and (not m.quando or m.preco[id]) then
      local _, _, _, _, _, classe = C_Item.GetItemInfoInstant(id)
      local equipavel = classe == 2 or classe == 4
      local alvo = U.Alvo(g, m.hist and m.hist[id], equipavel)
      local recebe = math.floor(alvo * (1 - ns.Mercado.TAXA))
      local ate = math.floor(recebe / MARGEM)
      if ate >= 1 and ate <= limite then
        local qtd = math.max(1, math.floor(math.min(g.dia, limite / ate)))
        local lucro = (recebe - ate) * qtd
        if lucro >= minimo then
          -- Material antes de equipamento avulso, que demora mais para achar comprador. E o que está
          -- longe do preço de compra desce: dificilmente baixa tanto.
          local preco = m.preco and m.preco[id]
          t[#t + 1] = { id = id, g = g, alvo = alvo, ate = ate, qtd = qtd, lucro = lucro, agora = preco and preco <= ate or false,
            nota = lucro * g.taxa * (equipavel and 0.5 or 1) * (preco and math.min(1, ate / preco) or 1) }
        end
      end
    end
  end
  table.sort(t, function(a, b) if a.agora ~= b.agora then return a.agora end if a.nota ~= b.nota then return a.nota > b.nota end return a.id < b.id end)
  local lista = {}
  for i = 1, math.min(#t, OLHAR) do
    if #lista >= MOSTRAR then break end
    local x = t[i]
    local info = ns.InfoItem(x.id) -- se faltar, o jogo carrega e a tela se refaz
    if info and info.qualidade ~= 0 and (ns.db.opcoes.mostrarNpc or not ns.Ofertas.Npc(x.id)) then
      local preco = m.preco[x.id]
      lista[#lista + 1] = { chave = "guia:" .. x.id, itemID = x.id, info = info, link = info.link, total = 1, guia = x.g, preco = preco,
        alvo = x.alvo, ate = x.ate, qtd = x.qtd, lucro = x.lucro, codigo = not preco and "scan" or preco <= x.ate and "barato" or "espere" }
    end
  end
  return lista
end

function U.Valores(x)
  return { x.preco and ns.Dinheiro(x.preco) or "sem preço", ns.Dinheiro(x.ate), ns.Dinheiro(x.alvo), U.Vendas(x.guia), U.Taxa(x.guia) }
end

function U.Cartao(x)
  local r = U.ROTULO[x.codigo]
  local t = { ("Compre até %s cada: vendendo por %s, sobram pelo menos 25%% depois da taxa do leilão."):format(ns.Dinheiro(x.ate), ns.Dinheiro(x.alvo)) }
  if x.codigo == "barato" then t[2] = "No último scan havia por menos que isso. Confira os anúncios de agora em Oportunidades de compra."
  elseif x.codigo == "espere" then t[2] = "Agora está mais caro que isso: espere baixar."
  else t[2] = "Escaneie o leilão para eu comparar com o preço de agora." end
  t[3] = ("Sugestão para o seu ouro: até %s por vez. Não é garantido que venda."):format(ns.Milhar(x.qtd))
  local uso = ns.Profissoes.Uso(x.itemID, x.info)
  if uso and uso.nome then t[#t + 1] = "Sua profissão também usa: " .. uso.nome .. "." end
  local quando = ns.Mercado.Dados().quando
  return { nome = x.link, selo = r[1], cor = { r[2], r[3], r[4] }, frase = table.concat(t, "\n"),
    quadros = {
      { "Compre até, cada", ns.Dinheiro(x.ate), { 0.45, 0.90, 0.45 } }, { "Menor preço agora, cada", x.preco and ns.Dinheiro(x.preco) or "sem preço" },
      { "Venda média na região", ns.Dinheiro(x.guia.venda) }, { "Vendas por dia na região", U.Vendas(x.guia) },
      { "Anúncios que vendem", U.Taxa(x.guia) },
    },
    nota = (x.preco and quando and "Preço do scan de " .. ns.Idade(quando) .. ". " or "") .. U.Fonte() }
end

function U.Situacao() return U.Tem() and ("dados de %s, região: %s"):format(U.Data(), U.Regiao()) or "sem dados de venda" end
function U.Vazio()
  if not U.Tem() then
    return "Esta lista precisa dos dados de venda do TradeSkillMaster. Rode o arquivo \"Atualizar guia\" no computador e depois dê /reload. Na primeira vez, feche e abra o jogo."
  end
  return "Nenhum item que vende bem cabe no seu ouro agora. Sugiro pôr no máximo 1/4 dele em cada item."
end

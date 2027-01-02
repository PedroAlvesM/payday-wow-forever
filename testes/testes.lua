-- Cenários. Cada um roda com um addon recém-carregado. Recebe novo() -> S, ns
local novo = ...
local ok, falhas = 0, {}
local function T(nome, fn)
  local certo, erro = pcall(fn)
  if certo then ok = ok + 1 else falhas[#falhas + 1] = nome .. " -> " .. tostring(erro) end
end
local function igual(a, b, m) if a ~= b then error((m or "") .. " esperado " .. tostring(b) .. ", veio " .. tostring(a), 2) end end
local function tem(texto, parte) if not texto:find(parte, 1, true) then error("nao achei '" .. parte .. "' em: " .. texto, 2) end end
local function linha(S, id, p, q) return { itemKey = S.chave(id), minPrice = p, totalQuantity = q } end
local function escanear(S)
  S.paginas = { { linha(S, 2589, 60, 500), linha(S, 900, 3000, 4) }, { linha(S, 2447, 50, 90), linha(S, 903, 20, 50) }, { linha(S, 900, 2500, 1) } }
  S.G.SlashCmdList.PAYDAY("escanear")
  S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  S.evento("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", S.paginas[2])
  S.evento("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", S.paginas[3])
end
local function abrir(S) S.evento("AUCTION_HOUSE_SHOW") if S.primeira() then S.G.SlashCmdList.PAYDAY("vender") end S.passar(0.01) end
local ALQ = { skillID = 171, name = "Alquimia", rank = 50, maxRank = 75 }

T("scan completo junta paginas e versoes", function()
  local S, ns = novo() abrir(S) escanear(S)
  local p, q, quando, v = ns.Mercado.Preco(900)
  igual(p, 2500) igual(q, 5) igual(v, true) assert(quando) igual(ns.Mercado.Varrendo(), nil)
end)
T("sem leilao aberto nao escaneia", function()
  local S, ns = novo() S.G.SlashCmdList.PAYDAY("escanear") igual(ns.Mercado.Varrendo(), nil) tem(S.falas[#S.falas], "abra o leil")
end)
T("fechar no meio preserva precos antigos", function()
  local S, ns = novo() abrir(S) escanear(S)
  S.G.SlashCmdList.PAYDAY("escanear")
  S.paginas = { { linha(S, 2589, 70, 10) }, {} } S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  S.evento("AUCTION_HOUSE_CLOSED") S.evento("AUCTION_HOUSE_CLOSED")
  igual(ns.Mercado.Preco(2589), 70) igual(ns.Mercado.Preco(2447), 50)
end)
T("servidor mudo encerra em 45 s", function()
  local S, ns = novo() abrir(S) S.G.SlashCmdList.PAYDAY("escanear") S.passar(46) igual(ns.Mercado.Varrendo(), nil)
end)
T("espera a vez quando o servidor esta ocupado", function()
  local S = novo() abrir(S) S.pronto = false S.G.SlashCmdList.PAYDAY("escanear") igual(S.mandou, nil)
  S.pronto = true S.evento("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") igual(S.mandou, "browse")
end)
T("evento de outra busca antes do pedido nao conta como scan", function()
  local S, ns = novo() abrir(S) S.pronto = false S.G.SlashCmdList.PAYDAY("escanear")
  S.paginas = { { linha(S, 2589, 1, 1) } } S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") igual(ns.Mercado.Varrendo().paginas, 0)
end)

T("evento repetido nao conta a primeira pagina duas vezes", function()
  local S, ns = novo() abrir(S) S.G.SlashCmdList.PAYDAY("escanear") S.paginas = { { linha(S, 2589, 60, 500) }, {} }
  S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  S.evento("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", {}) local _, q, _, v = ns.Mercado.Preco(2589) igual(q, 500) igual(v, nil)
end)

local function dec(ns, d)
  local b = { classe = 7, vendedor = 10, total = 10, leilao = 100, aVenda = 50, nivel = 16, reserva = 40, temScan = true }
  for k, v in pairs(d) do if v == "nil" then b[k] = nil else b[k] = v end end
  return ns.Veredito.Decidir(b)
end
T("vereditos", function()
  local _, ns = novo()
  local uso = function(e) return { estado = e, nome = "Alquimia" } end
  igual(dec(ns, {}).codigo, "anunciar")
  igual(dec(ns, { leilao = 11 }).codigo, "vender", "mal paga o vendedor")
  igual(dec(ns, { vendedor = 1000, leilao = 1200, total = 20 }).codigo, "vender", "margem menor que 20%")
  igual(dec(ns, { total = 1 }).codigo, "vender", "ganho pequeno")
  igual(dec(ns, { vinculado = true }).codigo, "vender", "vinculado")
  igual(dec(ns, { classe = 12 }).codigo, "guardar", "missao")
  igual(dec(ns, { uso = uso("agora") }).codigo, "guardar", "receita usa")
  local r = dec(ns, { uso = uso("agora"), total = 60 }) igual(r.codigo, "anunciar") igual(r.anunciar, 20)
  igual(dec(ns, { uso = uso("cinza") }).codigo, "anunciar", "receita cinza")
  igual(dec(ns, { uso = uso("depois"), leilao = 11 }).codigo, "guardar", "receita futura")
  igual(dec(ns, { uso = uso("ferramenta") }).codigo, "guardar")
  igual(dec(ns, { leilao = "nil", temScan = false }).codigo, "scan")
  igual(dec(ns, { leilao = "nil" }).codigo, "vender", "ninguem anuncia")
  igual(dec(ns, { vendedor = 0, leilao = "nil" }).codigo, "nada")
  igual(dec(ns, { vendedor = 0 }).codigo, "anunciar")
  tem(dec(ns, { aVenda = 1 }).motivo, "pouco confi")
end)
T("receitas do personagem mudam o veredito", function()
  local S, ns = novo() S.prof[171] = ALQ S.evento("SKILL_LINES_CHANGED")
  local info = ns.InfoItem(2447)
  igual(ns.Profissoes.Uso(2447, info).estado, "talvez")
  S.janela = 171 S.receitas = { [1] = { learned = true, relativeDifficulty = 0, mats = { 2447 } } }
  S.evento("TRADE_SKILL_SHOW") S.evento("TRADE_SKILL_LIST_UPDATE") S.passar(2)
  igual(ns.Profissoes.Uso(2447, info).estado, "agora")
  S.receitas[1].relativeDifficulty = 3 S.evento("TRADE_SKILL_LIST_UPDATE") S.passar(2)
  igual(ns.Profissoes.Uso(2447, info).estado, "cinza") igual(#ns.Profissoes.FaltaLer(), 0)
end)
T("sugestao de preco", function()
  local _, ns = novo() local f = ns.Mercado.Sugerir
  local function l(p, q, meu) return { preco = p, qtd = q, meu = meu } end
  igual(f({ l(100, 10), l(110, 10) }), 99)
  igual(f({ l(100, 10, true), l(110, 10) }), 100, "nao compete comigo")
  igual(f({ l(10, 1), l(100, 50), l(110, 50) }), 99, "ignora isca")
  igual(f({ l(1, 5) }), 1) igual(f({}), nil)
end)
T("dica do item", function()
  local S = novo() abrir(S) escanear(S) S.bolsa[1] = { id = 2589, n = 5 }
  local tt = S.G.GameTooltip tt.info = { getterName = "GetBagItem", getterArgs = { 0, 1 } }
  S.dica(tt, { id = 2589 })
  local t = table.concat(tt.linhas, "\n") tem(t, "Leilão") tem(t, "Vendedor") tem(t, "ANUNCIAR") tem(t, "5x")
  S.G.SlashCmdList.PAYDAY("item") tem(S.falas[#S.falas - 1], "ANUNCIAR")
end)
T("cinza comprado no leilao entra em Vender e pode ser anunciado (Pata de Coelho)", function()
  local S, ns = novo() S.itens[3300] = { "Pata de Coelho", 0, 9, 15, 0, true } S.bolsa = { { id = 3300, n = 5 } } S.faixas[3300] = { { 2001, 73 } }
  abrir(S) assert(not S.tela():find("Pata de Coelho", 1, true), "lixo comum continua fora")
  ns.Compras.Registrar(3300, 5, 500, S.G.time()) ns.Painel.IrPara("achados") ns.Painel.IrPara("vender") S.passar(0.5) S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 3300)
  tem(S.tela(), "Pata de Coelho") tem(S.tela(), "Este item é cinza") tem(S.tela(), "Última compra, cada\n" .. ns.Dinheiro(100)) igual(ns.LixoIgnorado(3300, 0), false) igual(ns.LixoIgnorado(2589, 0), true)
  S.passar(1) S.apertar("PAD1") S.passar(1) S.apertar("PAD1") igual(#S.posts, 1) igual(S.posts[1][1], 3300)
end)
T("cinza fica intocado na dica e na lista", function()
  local S, ns = novo() S.bolsa[1] = { id = 901, n = 1 } S.dica(S.G.GameTooltip, { id = 901 })
  igual(#S.G.GameTooltip.linhas, 0) igual(#(ns.LerBolsa()), 0)
end)

local function pronto(S) -- painel no leilão com 5 linhos e o preço conferido
  S.bolsa[1] = { id = 2589, n = 5 } S.bolsa[2] = { id = 901, n = 1 } S.bolsa[3] = { id = 900, n = 1 } S.bolsa[4] = { id = 903, n = 3 }
  abrir(S) escanear(S) S.faixas[2589] = { { 58, 100 }, { 60, 400 } } S.faixas[900] = { { 2500, 1 }, { 2600, 1 } }
  S.passar(0.5)
end
T("painel lista tudo que da para vender e confere o preco do escolhido", function()
  local S = novo() pronto(S) igual(#S.buscas, 1) igual(S.buscas[1], 900, "maior valor primeiro")
  tem(S.tela(), "Machado") tem(S.tela(), "Água") assert(not S.tela():find("Cinza", 1, true))
end)
T("anunciar pelo controle exige dois apertos", function()
  local S = novo() pronto(S) S.apertar("PADDDOWN") S.passar(0.5) S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  S.apertar("PAD1") igual(#S.posts, 0) tem(S.tela(), "Aperte de novo")
  S.apertar("PAD1") igual(#S.posts, 0, "toque duplo")
  S.passar(0.5) S.apertar("PAD1") igual(#S.posts, 1)
  local p = S.posts[1] igual(p[1], 2589) igual(p[2], 2) igual(p[3], 5) igual(p[4], 57)
  S.passar(0.5) S.apertar("PAD1") igual(#S.posts, 1, "nao repete esperando resposta")
  S.bolsa[1] = nil S.evento("AUCTION_HOUSE_AUCTION_CREATED", 1) tem(S.tela(), "Anunciado: 5x")
end)
T("equipamento usa PostItem sem lance", function()
  local S = novo() pronto(S) S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900), nil)
  S.apertar("PAD1") S.passar(0.5) S.apertar("PAD1") local p = S.posts[1] igual(p[1], 900) igual(p[4], 2499) igual(p[5], nil)
end)
T("mudar preco ou apertar B desarma", function()
  local S = novo() pronto(S) S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900), nil)
  S.apertar("PAD1") S.apertar("PADDRIGHT") S.passar(0.5) S.apertar("PAD1") igual(#S.posts, 0)
  S.apertar("PAD2") assert(S.quadros.PaydayPainel.visivel, "B so desarma") S.passar(0.5) S.apertar("PAD1") igual(#S.posts, 0)
end)
T("sem resposta do preco cai no scan e avisa", function()
  local S = novo() pronto(S) S.apertar("PAD1") tem(S.tela(), "Conferindo") S.passar(13) tem(S.tela(), "preço salvo")
end)
T("item sumiu da bolsa: nao anuncia", function()
  local S = novo() pronto(S) S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900), nil) S.apertar("PAD1") S.bolsa[3] = nil S.passar(0.5) S.apertar("PAD1") igual(#S.posts, 0)
end)
T("sem dinheiro para o deposito", function()
  local S = novo() S.dinheiro = 5 pronto(S) S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900), nil) S.apertar("PAD1") S.passar(0.5) S.apertar("PAD1") igual(#S.posts, 0) tem(S.tela(), "Falta dinheiro")
end)
T("aviso de manutencao pede confirmacao extra", function()
  local S = novo() pronto(S) S.pedeConfirmar = true S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900), nil)
  S.apertar("PAD1") S.passar(0.5) S.apertar("PAD1") tem(S.tela(), "manuten") S.passar(0.5) S.apertar("PAD1") igual(S.posts[2][1], "confirmado")
end)
T("quantidade: material muda, equipamento nao", function()
  local S = novo() pronto(S) S.apertar("PADLSHOULDER") tem(S.tela(), "um por vez")
  S.apertar("PADDDOWN") S.apertar("PADLSHOULDER") tem(S.tela(), "Quantidade\n4 de 5")
end)
T("botoes: pega ao abrir, solta ao fechar, L3 reabre", function()
  local S = novo() pronto(S) assert(S.binds.PAD1) S.apertar("PAD2") S.passar(0.01) igual(S.binds.PAD1, nil) assert(S.binds.PADLSTICK)
  S.apertar("PADLSTICK") S.passar(0.01) assert(S.binds.PAD1) S.evento("AUCTION_HOUSE_CLOSED") S.passar(0.01) igual(next(S.binds), nil)
end)
T("combate devolve os botoes", function()
  local S = novo() S.bolsa[1] = { id = 2589, n = 5 } S.G.SlashCmdList.PAYDAY("") S.passar(0.01) assert(S.binds.PAD1)
  S.evento("PLAYER_REGEN_DISABLED") S.combate = true S.passar(1) igual(next(S.binds), nil) S.combate = false S.evento("PLAYER_REGEN_ENABLED") S.passar(1) igual(next(S.binds), nil)
end)
T("no mouse nao pega botoes", function() local S = novo() S.controle = false pronto(S) igual(next(S.binds), nil) end)
local function mundo(S) abrir(S) escanear(S) S.evento("AUCTION_HOUSE_CLOSED") S.evento("PLAYER_ENTERING_WORLD") S.passar(4) end
local function saquear(S, espaco, item) S.evento("LOOT_READY") S.bolsa[espaco] = item S.evento("LOOT_CLOSED") S.evento("BAG_UPDATE_DELAYED") end
local function avisou(S) return S.quadros.PaydayAviso.visivel end
T("saque valioso avisa, mesmo em combate, e some sozinho", function()
  local S = novo() mundo(S) S.combate = true saquear(S, 1, { id = 900, n = 1 })
  assert(avisou(S)) tem(S.tela(), "Machado do Urso") tem(S.tela(), "varia com o b") igual(S.sons, 1)
  S.evento("BAG_UPDATE_DELAYED") igual(S.sons, 1, "nao repete") S.passar(7) assert(not avisou(S))
end)
T("saque comum, vinculado ou cinza nao avisa", function()
  local S = novo() mundo(S) saquear(S, 1, { id = 2589, n = 2 }) saquear(S, 2, { id = 900, n = 1, preso = true }) saquear(S, 3, { id = 901, n = 1 }) assert(not avisou(S))
end)
T("so conta o que entrou, nao a pilha toda", function()
  local S = novo() S.bolsa[1] = { id = 2589, n = 19 } mundo(S) saquear(S, 1, { id = 2589, n = 20 }) assert(not avisou(S))
  saquear(S, 2, { id = 2589, n = 20 }) assert(avisou(S))
end)
T("item que chega sem saque nao avisa", function()
  local S = novo() mundo(S) S.bolsa[1] = { id = 900, n = 1 } S.evento("BAG_UPDATE_DELAYED") assert(not avisou(S))
end)
T("raro sem preco avisa para conferir", function()
  local S = novo() mundo(S) saquear(S, 1, { id = 904, n = 1 }) tem(S.tela(), "Item raro sem pre")
end)
T("item ainda nao carregado avisa depois", function()
  local S = novo() mundo(S) local i = S.itens[900] local info = S.G.C_Item.GetItemInfo
  S.G.C_Item.GetItemInfo = function() return nil end saquear(S, 1, { id = 900, n = 1 }) assert(not avisou(S))
  S.G.C_Item.GetItemInfo = info S.passar(1.1) assert(avisou(S))
end)
T("aviso desligado e valor em pratas", function()
  local S = novo() mundo(S) S.G.SlashCmdList.PAYDAY("aviso desligar") saquear(S, 1, { id = 900, n = 1 }) assert(not avisou(S))
  S.G.SlashCmdList.PAYDAY("aviso 50") saquear(S, 2, { id = 900, n = 1 }) assert(not avisou(S))
  S.G.SlashCmdList.PAYDAY("aviso 10") saquear(S, 3, { id = 900, n = 1 }) assert(avisou(S))
end)
T("travar: solta no leilao, volta ao sair, destrava no segundo comando", function()
  local S = novo() mundo(S) saquear(S, 1, { id = 900, n = 1 }) S.G.SlashCmdList.PAYDAY("travar") igual(S.bolsa[1].travado, true)
  S.passar(7) assert(not avisou(S)) S.quadros.PaydayAviso.visivel = false for _, x in ipairs(S.textos) do x.texto = "" end
  abrir(S) igual(S.bolsa[1].travado, nil) tem(S.tela(), "Machado") S.evento("AUCTION_HOUSE_CLOSED") S.passar(1) igual(S.bolsa[1].travado, true)
  S.G.SlashCmdList.PAYDAY("travar") igual(S.bolsa[1].travado, nil) S.evento("BAG_UPDATE_DELAYED") igual(S.bolsa[1].travado, nil)
end)
local function comp(S, ns, id) return ns.Equipamento.Comparar(id, S.link(id), ns.InfoItem(id)) end
T("equipar: arma melhor, pior, proibida e de nivel alto", function()
  local S, ns = novo() S.usado[16] = 910
  local m = comp(S, ns, 911) igual(m.pct, 60) igual(m.espaco, 16)
  S.usado[16] = 911 igual(comp(S, ns, 910), nil) igual(comp(S, ns, 917), nil, "proibida") igual(comp(S, ns, 916), nil, "nivel 20")
end)
T("equipar: duas maos ganha da soma; escudo nao concorre com duas maos", function()
  local S, ns = novo() S.usado[16] = 911 S.usado[17] = 913 igual(comp(S, ns, 912).espaco, 16)
  S.usado[17] = 910 igual(comp(S, ns, 912), nil, "duas armas somam mais")
  S.usado[16], S.usado[17] = 912, 910 local m = comp(S, ns, 911) igual(m.espaco, 17, "troca a mais fraca")
  S.usado[16], S.usado[17] = 912, nil igual(comp(S, ns, 913), nil)
end)
T("equipar: anel troca o pior e espaco vazio conta", function()
  local S, ns = novo() local m = comp(S, ns, 914) igual(m.link, nil) tem(ns.Equipamento.Frase(m), "nada nesse")
  S.usado[11], S.usado[12] = 914, 915 igual(comp(S, ns, 914).espaco, 12)
end)
T("equipar: arvore de talentos muda a escolha", function()
  local S, ns = novo() S.usado[11], S.usado[12] = 914, 914 igual(comp(S, ns, 915), nil)
  S.pontos = { 7, 1, 0 } S.evento("PLAYER_TALENT_UPDATE") local _, n, nome = ns.Equipamento.Perfil() igual(n, 1) igual(nome, "Elemental")
  assert(comp(S, ns, 915)) S.G.SlashCmdList.PAYDAY("arvore 2") igual(comp(S, ns, 915), nil)
end)
local function botas(S)
  S.itens[930] = { "Botas com Fivelas", 2, 100, 4, 2, loc = "INVTYPE_FEET", nivel = 13, st = { RESISTANCE0_NAME = 54, ITEM_MOD_STAMINA_SHORT = 4, ITEM_MOD_INTELLECT_SHORT = 2, ITEM_MOD_SPELL_POWER_SHORT = 1 } }
  S.itens[931] = { "Sapatos Ferais do Lobo", 2, 100, 4, 2, loc = "INVTYPE_FEET", nivel = 13, st = { RESISTANCE0_NAME = 51, ITEM_MOD_AGILITY_SHORT = 3, ITEM_MOD_SPIRIT_SHORT = 3 } }
  S.usado[8] = 930
end
T("equipar: xama nao troca Vigor por Agilidade, que nao da poder de ataque a ele", function()
  for arv = 1, 3 do local S, ns = novo() botas(S) S.pontos[arv] = 9 igual(comp(S, ns, 931), nil, "arvore " .. arv) S.usado[8] = 931 assert(comp(S, ns, 930), "a do Vigor ganha") end
  local S, ns = novo() botas(S) local p = ns.Equipamento.Perfil() igual(p.forca, 2) igual(math.floor(p.agi * 100 + 0.5), 32, "0,1% de critico de 20 de dano por segundo, mais armadura")
  S.porPonto[2] = 2 assert(comp(S, ns, 931), "se o jogo der poder de ataque, vale")
end)
T("equipar: sem as contas do jogo usa a ultima leitura, ou o peso de reserva", function()
  local S, ns = novo() botas(S) S.dano = {} igual(ns.Equipamento.Perfil().agi, 0.4) igual(comp(S, ns, 931), nil)
  S.dano = { 36, 44, 2 } igual(ns.Equipamento.Perfil().forca, 2) S.porPonto[1] = 1 igual(ns.Equipamento.Perfil().forca, 1) S.dano = {} igual(ns.Equipamento.Perfil().forca, 1, "a ultima boa")
end)
T("equipar: diz para qual arvore comparou e avisa quando e palpite", function()
  local S, ns = novo() tem(ns.Equipamento.Para(), "é um palpite") S.pontos = { 0, 9, 1 } S.evento("PLAYER_TALENT_UPDATE") tem(ns.Equipamento.Para(), "Comparei para Aperfeiçoamento, pelos seus talentos. Destreza Mental: 0 de 3")
  S.usado[16] = 910 S.bolsa[1] = { id = 911, n = 1 } abrir(S) tem(S.tela(), "melhor que") tem(S.tela(), "Comparei para Aperfeiçoamento")
  botas(S) S.dica(S.G.GameTooltip, { id = 931 }) S.G.SlashCmdList.PAYDAY("comparar") local f = table.concat(S.falas, ";") tem(f, "Em uso: ") tem(f, "4 x 0.50 = 2.0") tem(f, "3 x 0.32 = 1.0") tem(f, "Não é melhor que o seu")
end)
T("equipar: Intelecto do xama de Aperfeicoamento depende dos talentos", function()
  local S, ns = novo() local E = ns.Equipamento local function int() return math.floor(E.Perfil().int * 100 + 0.5) end igual(int(), 50)
  S.destreza = 1 igual(int(), 50, "ainda nao avisou") S.evento("TRAIT_CONFIG_UPDATED") igual(int(), 83) S.destreza = 3 S.pontos = { 0, 8, 0 } S.evento("TRAIT_CONFIG_UPDATED") igual(int(), 150) tem(E.Para(), "Destreza Mental: 3 de 3, então cada ponto de Intelecto dá 1,00 de poder de ataque")
  S.rapidez = 2 S.evento("TRAIT_CONFIG_UPDATED") igual(int(), 162) assert(E.Perfil().int < E.Perfil().forca, "Forca continua na frente") assert(E.Perfil().int > E.Perfil().agi)
  S.dano = {} igual(int(), 162, "nao depende das outras contas") S.G.SlashCmdList.PAYDAY("arvore 1") igual(int(), 60, "Elemental nao muda")
  S, ns = novo() S.semNos = true S.destreza = 3 igual(ns.Equipamento.Perfil().int, 0.5) S.G.SlashCmdList.PAYDAY("arvore 2") tem(ns.Equipamento.Para(), "Não consegui ler o talento Destreza Mental")
end)
T("equipar: sem dados do jogo nao arrisca", function()
  local S, ns = novo() S.usado[16] = 910 S.semDados = true igual(comp(S, ns, 911), nil)
  S.semDados = false S.classe = "MONGE" igual(comp(S, ns, 911), nil)
end)
T("equipar: aparece na dica e avisa no saque, ate vinculado", function()
  local S = novo() S.usado[16] = 910 mundo(S) saquear(S, 1, { id = 911, n = 1, preso = true })
  assert(avisou(S)) tem(S.tela(), "Equipe! Cerca de 60% melhor") S.dica(S.G.GameTooltip, { id = 911 }) tem(table.concat(S.G.GameTooltip.linhas, "\n"), "EQUIPAR")
end)
T("equipar: no leilao fica no fim da lista", function()
  local S, ns = novo() S.usado[16] = 910 S.bolsa[1] = { id = 911, n = 1 } S.bolsa[2] = { id = 2589, n = 5 }
  abrir(S) S.paginas = { { linha(S, 911, 9000, 9), linha(S, 2589, 60, 500) } } S.G.SlashCmdList.PAYDAY("escanear") S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  S.passar(0.5) igual(S.buscas[1], 2589) tem(S.tela(), "EQUIPAR") S.apertar("PADDDOWN") tem(S.tela(), "depois de equipar")
end)
local function achar(S)
  S.usado[16] = 910 S.dinheiro = 20000 abrir(S) S.G.SlashCmdList.PAYDAY("achados")
  S.paginas = { { linha(S, 911, 3000, 2), linha(S, 917, 100, 1), linha(S, 916, 100, 1), linha(S, 912, 15000, 1) }, { linha(S, 918, 500, 3), linha(S, 910, 10, 9) } }
  S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") S.evento("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", S.paginas[2])
end
T("achados: filtra, confere ao vivo e ordena por custo-beneficio", function()
  local S, ns = novo() achar(S) igual(S.consulta.minLevel, 4) igual(S.consulta.maxLevel, 16) igual(S.consulta.filters[1], 2)
  local urso = "|cff|Hitem:918:7|h[Peitoral Verde do Urso]|h|r" S.bonus = { [urso] = { ITEM_MOD_STRENGTH_SHORT = 5 } }
  S.faixas[918] = { { 400, 1 }, { 600, 1, false, urso } } S.faixas[911] = { { 3000, 1 }, { 12000, 1 } }
  local vistos = {} for _ = 1, 5 do local id = S.buscas[#S.buscas] if id and not vistos[id] then vistos[id] = true S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(id)) end end
  assert(vistos[911] and vistos[918] and not vistos[917] and not vistos[916] and not vistos[912], "fila")
  local l = ns.Achados.lista igual(#l, 2) igual(l[1].itemID, 911) igual(l[1].preco, 3000) igual(l[2].preco, 600) igual(l[2].link, urso)
  tem(S.tela(), "+60%") tem(S.tela(), "ESPAÇO VAZIO")
  S.apertar("PAD1") igual(S.fav, 911) igual(#S.posts, 0) tem(S.tela(), "favoritos") S.apertar("PAD1") igual(S.fav, nil)
end)
T("achados: anuncio proprio e acima do teto ficam fora", function()
  local S, ns = novo() achar(S) S.faixas[911] = { { 3000, 1, true }, { 12000, 1 } } S.passar(30) igual(#ns.Achados.lista, 0) igual(ns.Achados.Procurando(), nil) tem(S.tela(), "Nada melhor")
end)
T("achados: fechar no meio para, scan e achados nao se misturam", function()
  local S, ns = novo() achar(S) S.G.SlashCmdList.PAYDAY("escanear") igual(ns.Mercado.Varrendo(), nil)
  S.evento("AUCTION_HOUSE_CLOSED") igual(ns.Achados.Procurando(), nil) S.passar(70) abrir(S) tem(S.tela(), "o que você pode vender")
  S.G.SlashCmdList.PAYDAY("escanear") S.G.SlashCmdList.PAYDAY("achados") igual(ns.Achados.Procurando(), nil) tem(S.tela(), "Espere o scan")
end)
T("achados: servidor mudo encerra", function()
  local S, ns = novo() abrir(S) S.G.SlashCmdList.PAYDAY("achados") S.passar(61) igual(ns.Achados.Procurando(), nil)
end)
-- ofertas
local function ctx(t) local c = { vendedor = 0, nivel = 1, teto = 10000 } for k, v in pairs(t) do c[k] = v end return c end
local function an(t) local r = {} for i, x in ipairs(t) do r[i] = { id = i, preco = x[1], qtd = x[2], lance = x[3], meu = x.meu, lanceMeu = x.lanceMeu, nome = x.nome or "a" } end return r end
local M4 = { { 10, 20 }, { 100, 5 }, { 101, 5 }, { 102, 5 } }
T("ofertas: mercadoria barata leva a faixa inteira e desconta a taxa", function()
  local _, ns = novo() local o = ns.Ofertas.AvaliarMercadoria(an(M4), ctx { hist = { 90, 100, 110 } })[1]
  igual(o.qtd, 20) igual(o.custo, 200) igual(o.revenda, 99) igual(o.ganho, 94 * 20 - 200) igual(o.confianca, "boa")
  igual(#ns.Ofertas.AvaliarMercadoria(an(M4), ctx { hist = { 11, 11, 11 } }), 0, "historico derruba")
  igual(#ns.Ofertas.AvaliarMercadoria(an { { 10, 20 }, { 100, 15 } }, ctx { hist = { 100 }, teto = 150 }), 0, "um scan nao basta para levar parte")
end)
T("ofertas: sem base suficiente nao aposta; base fraca aparece marcada, sem limite", function()
  local _, ns = novo() local A = ns.Ofertas.AvaliarMercadoria
  igual(#A(an { { 10, 20 }, { 100, 5 } }, ctx {}), 0) igual(#A(an { { 10, 20 }, { 100, 5 } }, ctx { hist = { 100 } }), 0)
  igual(A(an(M4), ctx {})[1].confianca, "fraca") igual(A(an(M4), ctx { teto = 200 })[1].custo, 200)
end)
T("oportunidades: com pouco dinheiro leva parte da pilha e avisa a sobra", function()
  local _, ns = novo() local A = ns.Ofertas.AvaliarMercadoria
  local pano = an { { 20, 200 }, { 60, 300 }, { 61, 100 }, { 62, 100 } }
  local o = A(pano, ctx { hist = { 60, 60, 60 }, teto = 22800, nivel = 16 })[1]
  igual(o.confianca, "boa") igual(o.qtd, 200)
  o = A(pano, ctx { hist = { 60, 60, 60 }, teto = 900, nivel = 16 })[1]
  igual(o.max, 200) igual(o.confianca, "fraca") o.link = "x" o.itemID = 2589 igual(ns.Ofertas.Vale(o, 900), false, "45 de 200: os outros 155 vendem antes") igual(ns.Ofertas.Vale(o, 4000), true) igual(ns.Ofertas.Vale(o, 3900), true, "sobram so 5") igual(ns.Ofertas.Vale(o, 3000), false, "sobram 50")
  igual(#A(an { { 20, 5000 }, { 60, 300 } }, ctx { hist = { 60, 60, 60 }, teto = 4500 }), 0, "o preco caiu de verdade")
end)
T("oportunidades: material da profissao mais barato que o normal", function()
  local _, ns = novo() local A = ns.Ofertas.AvaliarMercadoria
  local an2 = an { { 45, 100 }, { 60, 100 } }
  igual(#A(an2, ctx { hist = { 60, 60 } }), 0)
  local o = A(an2, ctx { hist = { 60, 60 }, uso = "Alfaiataria", falta = 30 })[1]
  igual(o.confianca, "usar") igual(o.qtd, 30) igual(o.ganho, 450) o.link = "x" tem(ns.Ofertas.Detalhe(o), "Para usar em Alfaiataria")
  igual(A(an2, ctx { hist = { 60, 60 }, uso = "Alfaiataria", falta = 30, teto = 450 })[1].qtd, 10)
  igual(#A(an { { 50, 100 }, { 60, 100 } }, ctx { hist = { 60, 60 }, uso = "Alfaiataria", falta = 30 }), 0, "so 17% mais barato")
end)
T("ofertas: abaixo do vendedor e certo, mesmo em parte", function()
  local _, ns = novo() local o = ns.Ofertas.AvaliarMercadoria(an { { 10, 50 }, { 30, 9 } }, ctx { vendedor = 25, teto = 200 })[1]
  igual(o.confianca, "certo") igual(o.qtd, 20) igual(o.ganho, 300)
  igual(#ns.Ofertas.AvaliarMercadoria(an { { 10, 50, meu = true } }, ctx { vendedor = 25 }), 0, "anuncio meu")
end)
T("ofertas: item compara so com o mesmo bonus; compra e lance", function()
  local _, ns = novo() local A = ns.Ofertas.AvaliarItem
  local r = A(an { { 100, 1, 20 }, { 1000, 1 }, { 1100, 1 }, { 1200, 1 } }, ctx { equipavel = true })
  igual(#r, 1) igual(r[1].tipo, "comprar") igual(r[1].ganho, math.floor(999 * 0.95) - 100)
  r = A(an { { 900, 1, 100 }, { 1000, 1 }, { 1100, 1 }, { 1200, 1 } }, ctx { equipavel = true }) igual(#r, 1) igual(r[1].tipo, "lance") igual(r[1].custo, 100)
  igual(#A(an { { 100, 1 }, { 1000, 1, nome = "b" }, { 1100, 1, nome = "b" }, { 1200, 1, nome = "b" } }, ctx { equipavel = true, hist = { 1000, 1000, 1000 } }), 0)
  igual(#A(an { { 0, 1, 100, lanceMeu = true } }, ctx { vendedor = 500 }), 0) igual(A(an { { 0, 1, 100 } }, ctx { vendedor = 500 })[1].confianca, "certo")
end)
local function ofertas(S, ns)
  S.dinheiro = 20000 abrir(S) local d = ns.Mercado.Dados() d.hist = { [2589] = { 60, 60, 61 } } d.histQuando = S.G.time()
  S.paginas = { { linha(S, 2589, 20, 900), linha(S, 2447, 50, 90), linha(S, 900, 400, 3) } } S.G.SlashCmdList.PAYDAY("oportunidades") igual(S.mandou, "browse")
  S.faixas[2589] = { { 20, 40 }, { 60, 100 }, { 61, 100 }, { 62, 100 } }
  S.faixas[900] = { { 9000, 1, id = 71, lance = 100, tempo = 0 }, { 400, 1, id = 72 } }
  S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") S.passar(1)
  igual(#d.hist[2589], 3, "scan seguido nao entra no historico")
  for _ = 1, 4 do local id = S.buscas[#S.buscas] if id then S.evento(id == 900 and "ITEM_SEARCH_RESULTS_UPDATED" or "COMMODITY_SEARCH_RESULTS_UPDATED", id == 900 and S.chave(900) or id) end end
end
local function ir(S, ns, tipo, id) for _ = 1, 9 do local t = S.tela() local o for _, x in ipairs(ns.Ofertas.lista) do if x.itemID == id and x.tipo == tipo then o = x end end
  assert(o, "sem oferta") if t:find(ns.Ofertas.Detalhe(o), 1, true) then return o end S.apertar("PADDDOWN") end error("nao cheguei") end
T("ofertas: do scan a compra de mercadoria, com cotacao e dois apertos", function()
  local S, ns = novo() ofertas(S, ns) local o = ir(S, ns, "comprar", 2589) igual(o.qtd, 40) igual(o.custo, 800)
  S.apertar("PADLSHOULDER") igual(o.qtd, 35) igual(o.custo, 700) S.apertar("PADRSHOULDER")
  S.apertar("PAD1") igual(S.cotou[2], 40) igual(#S.compras, 0) S.apertar("PAD1") igual(#S.compras, 0, "sem cotacao")
  S.evento("COMMODITY_PRICE_UPDATED", 20, 800) tem(S.tela(), "Confirmar: comprar 40x") S.apertar("PAD1") igual(#S.compras, 0, "toque duplo")
  S.passar(1) S.apertar("PAD1") igual(#S.compras, 1) S.apertar("PAD1") igual(#S.compras, 1, "repetida")
  S.evento("COMMODITY_PURCHASE_SUCCEEDED") tem(S.tela(), "Comprado: 40x")
end)
T("ofertas: preco subiu, cotacao venceu ou B: nada e comprado", function()
  local S, ns = novo() ofertas(S, ns) ir(S, ns, "comprar", 2589) S.apertar("PAD1") S.evento("COMMODITY_PRICE_UPDATED", 20, 800) S.apertar("PAD2") S.passar(1)
  igual(S.cancelou, 1) assert(ns.Painel.quadro:IsShown()) S.apertar("PAD1") S.evento("COMMODITY_PRICE_UPDATED", 20, 800) S.passar(1) S.cotacao = 0 S.apertar("PAD1") tem(S.tela(), "venceu")
  S.apertar("PAD1") S.evento("COMMODITY_PRICE_UPDATED", 21, 801) tem(S.tela(), "preço mudou") S.passar(1) igual(#S.compras, 0)
end)
T("ofertas: lance e compra de item conferem o leilao antes", function()
  local S, ns = novo() ofertas(S, ns) ir(S, ns, "lance", 900) tem(S.tela(), "30 min") S.apertar("PAD1") S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900))
  tem(S.tela(), "Confirmar: lance") S.passar(1) S.apertar("PAD1") igual(S.compras[1][1], 71) igual(S.compras[1][2], 100)
  S.evento("AUCTION_HOUSE_SHOW_NOTIFICATION", 0) tem(S.tela(), "Lance dado")
  S, ns = novo() S.itens[900][3] = 9000 S.faixas[900] = nil ofertas(S, ns) S.itens[900][3] = 500
  ir(S, ns, "comprar", 900) S.apertar("PAD1") S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900)) tem(S.tela(), "comprar 1x") S.passar(1)
  S.apertar("PAD1") igual(S.compras[1][1], 72) igual(S.compras[1][2], 400) S.evento("AUCTION_HOUSE_PURCHASE_COMPLETED", 5) igual(#S.compras, 1)
  tem(S.tela(), "Comprando") S.evento("AUCTION_HOUSE_PURCHASE_COMPLETED", 72) tem(S.tela(), "Comprado: 1x")
end)
T("ofertas: fechar o painel pausa e reabrir continua; compra avisa no chat", function()
  local S, ns = novo() S.dinheiro = 20000 S.faixas[2589] = { { 5, 40 } } S.faixas[2447] = { { 5, 40 } } abrir(S)
  S.paginas = { { linha(S, 2589, 5, 40), linha(S, 2447, 5, 40) } } S.G.SlashCmdList.PAYDAY("oportunidades") S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") S.passar(0.5)
  igual(#S.buscas, 1) S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", S.buscas[1]) igual(#ns.Ofertas.lista, 1) igual(#S.buscas, 2)
  S.apertar("PAD2") S.passar(9) igual(#ns.Ofertas.lista, 1) igual(#S.buscas, 2) S.apertar("PADLSTICK") igual(#S.buscas, 3)
  S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", S.buscas[3]) igual(#ns.Ofertas.lista, 2)
  S.passar(1) S.apertar("PAD1") S.evento("COMMODITY_PRICE_UPDATED", 5, 200) S.passar(1) S.apertar("PAD1") S.passar(0.1) S.apertar("PAD2") S.evento("COMMODITY_PURCHASE_SUCCEEDED")
  tem(S.falas[#S.falas], "Comprado")
end)
T("oportunidades: gastar ou perder dinheiro ajusta a lista", function()
  local S, ns = novo() ofertas(S, ns) local o = ir(S, ns, "comprar", 2589) tem(S.tela(), "seu ouro: 2")
  S.dinheiro = 700 S.evento("PLAYER_MONEY") for _, x in ipairs(ns.Ofertas.lista) do assert(x.custo <= 700, "a sugestao cabe") end
  igual(o.max, 40) igual(o.gastar, 175) igual(o.sugerido, 0) igual(o.qtd, 35, "a compra que da lucro") igual(o.custo, 700) S.dinheiro = 500 S.evento("PLAYER_MONEY") for _, x in ipairs(ns.Ofertas.lista) do assert(x.itemID ~= 2589, "25 de 40: os 15 que sobram vendem antes") end S.dinheiro = 0 S.evento("PLAYER_MONEY") igual(#ns.Ofertas.lista, 0)
end)
T("oportunidades: sugere quanto gastar, mas a escolha vai ate o ouro todo", function()
  local S, ns = novo() ofertas(S, ns) local o = ir(S, ns, "comprar", 2589) S.dinheiro = 800 S.evento("PLAYER_MONEY")
  igual(o.sugerido, 0) igual(o.qtd, 40) tem(S.tela(), "Sugestão: gastar até") tem(S.tela(), "25% do seu ouro") tem(S.tela(), "Só isso não dá lucro") tem(S.tela(), "acima; a escolha é sua")
  for _ = 1, 6 do S.apertar("PADLSHOULDER") end igual(o.qtd, 10) igual(o.revenda, 19) igual(o.ganho, 18 * 10 - 200) tem(S.tela(), "PERDE ~") tem(S.tela(), "Prejuízo estimado: " .. ns.Dinheiro(20)) tem(S.tela(), "Levando só 10, sobram 30 baratos")
  for _ = 1, 9 do S.apertar("PADRSHOULDER") end igual(o.qtd, 40) igual(o.custo, 800) S.evento("PLAYER_MONEY") igual(o.qtd, 40, "nao desfaz a escolha")
  S.apertar("PAD1") igual(S.cotou[2], 40) S.evento("COMMODITY_PRICE_UPDATED", 20, 800) S.passar(1) S.apertar("PAD1") igual(#S.compras, 1)
end)
T("oportunidades: a sugestao por cor e a parada nela", function()
  local _, ns = novo() local function s(cor, preco, dinheiro) local o = { confianca = cor, niveis = { { preco = preco, qtd = 100 } }, max = 100, unidade = 99 } ns.Ofertas.Sugerir(o, dinheiro) return o end
  igual(s("certo", 10, 1000).qtd, 50) igual(s("boa", 10, 1000).qtd, 25) igual(s("usar", 10, 1000).qtd, 25) igual(s("fraca", 10, 1000).qtd, 10)
  local o = s("boa", 90, 100) igual(o.sugerido, 0) igual(o.qtd, 1) igual(o.custo, 90)
  o = s("boa", 10, 1000) ns.Ofertas.Quantidade(o, -1) ns.Ofertas.Quantidade(o, 1) igual(o.qtd, 25) o.qtd = 23 ns.Ofertas.Quantidade(o, 1) igual(o.qtd, 25) ns.Ofertas.Quantidade(o, 1) igual(o.qtd, 30)
end)
local function reabrir(S, ns, depois) S.evento("AUCTION_HOUSE_CLOSED") S.salto = depois S.passar(1) S.mandou = nil abrir(S) end
T("oportunidades: o card poe o preco medio e o quanto vende ao lado", function()
  local S, ns = novo() ofertas(S, ns) ir(S, ns, "comprar", 2589)
  tem(S.tela(), "Menor preço agora, cada\n" .. ns.Dinheiro(20)) tem(S.tela(), "Preço médio, cada\n" .. ns.Dinheiro(60)) tem(S.tela(), "Saída estimada\nainda não sei") tem(S.tela(), "não vendas")
  local d = ns.Mercado.Dados() d.saida = { [2589] = { 100, 3 } } d.saidaHoras = 24 ns.Painel.Desenhar() tem(S.tela(), "Saída estimada\n~100 por dia")
  for _, o in ipairs(ns.Ofertas.lista) do if o.itemID == 900 then o.normal, o.vistos = 77, 5 end end
  ir(S, ns, "lance", 900) tem(S.tela(), "Lance de agora\n" .. ns.Dinheiro(100)) tem(S.tela(), "Preço médio, cada\nvaria") tem(S.tela(), "bônus diferentes")
end)
T("oportunidades: com menos de 3 scans nao mostra preco medio como certo", function()
  local S, ns = novo() ofertas(S, ns) local o = ir(S, ns, "comprar", 2589) o.vistos = 2 ns.Painel.Desenhar() tem(S.tela(), "Preço médio hoje, cada\n" .. ns.Dinheiro(61)) tem(S.tela(), "tenho 2.")
  o.media = nil ns.Painel.Desenhar() tem(S.tela(), "Preço médio, cada\nainda não sei")
end)
T("oportunidades: o scan salvo nao conta como scan anterior", function()
  local S, ns = novo() S.dinheiro = 20000 S.faixas[2589] = { { 5, 40 }, { 60, 100 }, { 61, 100 } } abrir(S) local d = ns.Mercado.Dados()
  d.quando = S.G.time() d.histQuando = d.quando d.preco[2589], d.qtd[2589] = 5, 40 d.hist = { [2589] = { 60, 60, 60, 5 } } ns.Painel.IrPara("ofertas") S.passar(1) S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  igual(ns.Ofertas.lista[1].vistos, 3) igual(#d.hist[2589], 4)
end)
T("oportunidades: abre na hora com a lista salva e avisa que esta atualizando", function()
  local S, ns = novo() ofertas(S, ns) local n = #ns.Ofertas.lista assert(n >= 2) reabrir(S, ns, 3 * 3600) igual(#ns.Ofertas.lista, 0)
  ns.Painel.IrPara("ofertas") igual(#ns.Ofertas.lista, n) igual(S.mandou, "browse") tem(S.tela(), "Lista salva há 3 h. Buscando atualização: escaneando") tem(S.tela(), "Linho") tem(S.tela(), "Preços de há 3 h")
  -- o Linho ficou mais caro que a oportunidade: some; o lance continua e vira novo
  S.faixas[2589] = { { 60, 100 }, { 61, 100 } } S.paginas = { { linha(S, 2589, 20, 900), linha(S, 900, 400, 3) } } local antes = #S.buscas S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") igual(#ns.Ofertas.lista, n) S.passar(1)
  for _ = 1, 3 do local id = S.buscas[#S.buscas] if #S.buscas > antes then S.evento(id == 900 and "ITEM_SEARCH_RESULTS_UPDATED" or "COMMODITY_SEARCH_RESULTS_UPDATED", id == 900 and S.chave(900) or id) end end
  for _, o in ipairs(ns.Ofertas.lista) do igual(o.antiga, nil) assert(o.itemID ~= 2589, "sumiu do leilao") end assert(#ns.Ofertas.lista > 0) tem(S.tela(), "Sem os dados de venda do TSM")
end)
T("oportunidades: preco antigo nao e comprado; A confere o item primeiro", function()
  local S, ns = novo() ofertas(S, ns) reabrir(S, ns, 1800) ns.Painel.IrPara("ofertas") S.cotou = nil S.passar(0.5) igual(S.mandou, nil, "scan de meia hora serve") tem(S.tela(), "conferindo 1 de")
  local primeiro = S.buscas[#S.buscas] local outro = primeiro == 2589 and 900 or 2589 ir(S, ns, outro == 900 and "lance" or "comprar", outro) S.apertar("PAD1") tem(S.tela(), "preço é antigo") igual(S.cotou, nil) igual(#S.compras, 0) igual(ns.Ofertas.Armada(), false)
  S.evento(primeiro == 900 and "ITEM_SEARCH_RESULTS_UPDATED" or "COMMODITY_SEARCH_RESULTS_UPDATED", primeiro == 900 and S.chave(900) or primeiro) S.passar(0.1) igual(S.buscas[#S.buscas], outro, "passou na frente")
end)
T("oportunidades: cada item conferido troca o antigo, e o que nao e mais suspeito sai no fim", function()
  local S, ns = novo() ofertas(S, ns) reabrir(S, ns, 1800) local salvos = ns.char.ofertas.itens
  local extra = {} for k, v in pairs(salvos[1]) do extra[k] = v end extra.itemID, extra.chave, extra.tipo = 2770, "oferta:2770:comprar", "comprar" salvos[#salvos + 1] = extra
  ns.Painel.IrPara("ofertas") S.passar(0.5) local function conta(id) local n = 0 for _, o in ipairs(ns.Ofertas.lista) do if o.itemID == id then n = n + 1 end end return n end
  local total = #ns.Ofertas.lista igual(conta(2770), 1)
  local function responde() local id = S.buscas[#S.buscas] S.evento(id == 900 and "ITEM_SEARCH_RESULTS_UPDATED" or "COMMODITY_SEARCH_RESULTS_UPDATED", id == 900 and S.chave(900) or id) S.passar(0.1) return id end
  local antes = conta(S.buscas[#S.buscas]) local id = responde() igual(conta(id), antes, "sem repetir") igual(#ns.Ofertas.lista, total) for _ = 1, 3 do responde() end igual(conta(2770), 0) igual(ns.Ofertas.Frase(), nil)
end)
T("oportunidades: A no antigo passa na frente de quem ja estava na fila", function()
  local S, ns = novo() S.dinheiro = 100000 for _, id in ipairs { 2589, 2447, 2770, 903 } do S.itens[id][3] = 50 S.faixas[id] = { { 5, 40 } } end abrir(S)
  S.paginas = { { linha(S, 2589, 5, 40), linha(S, 2447, 5, 40), linha(S, 2770, 5, 40), linha(S, 903, 5, 40) } } S.G.SlashCmdList.PAYDAY("oportunidades") S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") S.passar(0.5)
  local ordem = {} for i = 1, 4 do ordem[i] = S.buscas[#S.buscas] S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", ordem[i]) S.passar(0.1) end igual(#ns.Ofertas.lista, 4)
  reabrir(S, ns, 600) ns.Painel.IrPara("ofertas") S.passar(0.5) igual(S.buscas[#S.buscas], ordem[1]) ir(S, ns, "comprar", ordem[4]) S.apertar("PAD1")
  S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", ordem[1]) S.passar(0.1) igual(S.buscas[#S.buscas], ordem[4])
end)
T("oportunidades: lista de mais de 48 h, de outro mercado ou acima do bolso nao volta", function()
  local S, ns = novo() ofertas(S, ns) reabrir(S, ns, 49 * 3600) ns.Painel.IrPara("ofertas") igual(#ns.Ofertas.lista, 0)
  S, ns = novo() ofertas(S, ns) reabrir(S, ns, 60) ns.char.ofertas.mercado = "x" ns.Painel.IrPara("ofertas") igual(#ns.Ofertas.lista, 0)
  S, ns = novo() ofertas(S, ns) reabrir(S, ns, 3 * 3600) S.dinheiro = 0 ns.Painel.IrPara("ofertas") igual(#ns.Ofertas.lista, 0)
end)
T("ofertas: anuncio que sumiu nao e comprado", function()
  local S, ns = novo() ofertas(S, ns) ir(S, ns, "lance", 900) S.apertar("PAD1") S.faixas[900][1].lance = 105 S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900))
  tem(S.tela(), "preço mudou") S.passar(1) igual(#S.compras, 0)
end)
T("ofertas: fechar o leilao no meio limpa tudo; erro e silencio avisam", function()
  local S, ns = novo() ofertas(S, ns) ir(S, ns, "comprar", 2589) S.apertar("PAD1") S.evento("AUCTION_HOUSE_CLOSED") igual(#ns.Ofertas.lista, 0) igual(ns.Ofertas.Armada(), false) S.passar(20)
  local S2, n2 = novo() ofertas(S2, n2) ir(S2, n2, "lance", 900) S2.apertar("PAD1") S2.evento("ITEM_SEARCH_RESULTS_UPDATED", S2.chave(900)) S2.passar(1) S2.apertar("PAD1") S2.passar(13) tem(S2.tela(), "antes de repetir")
end)
local function scan(S, itens) local p = {} for _, x in ipairs(itens) do p[#p + 1] = linha(S, x[1], x[2], x[3]) end S.paginas = { p } S.G.SlashCmdList.PAYDAY("escanear") S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") S.passar(1) end
T("vendidos: estima pelo que some entre scans completos", function()
  local S, ns = novo() abrir(S) scan(S, { { 2589, 50, 500 }, { 2447, 900, 20 } }) S.salto = 2 * 3600 scan(S, { { 2589, 50, 400 }, { 2447, 900, 10 } })
  igual(ns.Vendas.PorDia(2589), nil, "cedo") S.salto = 4 * 3600 scan(S, { { 2589, 50, 300 }, { 2447, 900, 0 }, { 903, 10, 5 } })
  assert(math.abs(ns.Vendas.PorDia(2589) - 1200) < 2, ns.Vendas.PorDia(2589)) igual(ns.Vendas.PorDia(903), nil)
  S.G.SlashCmdList.PAYDAY("vendidos") tem(S.tela(), "estimativa") tem(S.tela(), "~1.200 por dia") tem(S.tela(), "vencido ou cancelado")
  S.salto = 40 * 3600 scan(S, { { 2589, 50, 1 } }) assert(math.abs(ns.Vendas.PorDia(2589) - 1200) < 2, "mais de 24 h nao conta")
end)
T("vendidos: scan interrompido nao vira venda", function()
  local S, ns = novo() abrir(S) scan(S, { { 2589, 50, 500 } }) S.salto = 7200 S.G.SlashCmdList.PAYDAY("escanear") S.paginas = { { linha(S, 2589, 50, 5) }, {} } S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  S.evento("AUCTION_HOUSE_CLOSED") abrir(S) S.salto = 14400 scan(S, { { 2589, 50, 1 } }) igual(ns.Mercado.Dados().saida[2589], nil)
end)
T("vendidos: scans em pouco tempo ainda nao bastam", function()
  local S, ns = novo() abrir(S) for i = 0, 2 do S.salto = i * 3600 scan(S, { { 2589, 50, 500 - i * 100 } }) end
  igual(ns.Vendas.PorDia(2589), nil, "so 2 horas") S.salto = 4 * 3600 scan(S, { { 2589, 50, 200 } }) assert(ns.Vendas.PorDia(2589), "4 horas bastam")
end)
T("vendidos: ordem por dinheiro ou quantidade", function()
  local S, ns = novo() abrir(S) for i = 0, 2 do S.salto = i * 7200 scan(S, { { 2589, 10, 500 - i * 100 }, { 2447, 900, 90 - i * 10 } }) end
  igual(ns.Vendas.Lista()[1].itemID, 2447) S.G.SlashCmdList.PAYDAY("vendidos") S.apertar("PADRSHOULDER") igual(ns.Vendas.Lista()[1].itemID, 2589) S.apertar("PAD1") igual(#S.posts, 0)
end)
T("suas vendas: le o correio uma vez so por carta", function()
  local S, ns = novo() local v = ns.char.vendas.itens
  S.correio = { { "Linho", 1000, 20, 29.5, 1010, 60, 50 }, { "Linho", 1000, 20, 29.5, 1010, 60, 50 }, { "Linho", 1000, 20, 29.5, 0, 0, 0, tipo = "buyer" } }
  S.evento("MAIL_INBOX_UPDATE") S.evento("MAIL_INBOX_UPDATE") igual(v.Linho.vezes, 2) igual(v.Linho.qtd, 40) igual(v.Linho.recebido, 1900)
  table.remove(S.correio, 1) S.salto = 3600 S.correio[1][4] = 29.5 - 1 / 24 S.evento("MAIL_INBOX_UPDATE") igual(v.Linho.vezes, 2, "carta que ficou")
  S.correio[3] = { "Linho", 1000, 20, 30, 0, 60, 50 } S.evento("MAIL_INBOX_UPDATE") igual(v.Linho.vezes, 3) igual(v.Linho.recebido, 2850)
  S.G.SlashCmdList.PAYDAY("vendidos") S.passar(0.01) S.apertar("PAD4") tem(S.tela(), "Você vendeu 60 em 3 vendas") S.apertar("PAD2") S.passar(0.01) S.G.SlashCmdList.PAYDAY("vender") tem(S.tela(), "sua bolsa")
end)
local function av(ns, d) local b = { preco = 100, qtd = 20, vendedor = 10, nivel = 16, deposito = 50, segundos = 36000, outros = {} } for k, v in pairs(d) do b[k] = v end
  if d.o then b.outros = {} for i, x in ipairs(d.o) do b.outros[i] = { preco = x[1], qtd = x[2] } end end return ns.Anuncios.Avaliar(b) end
T("anunciados: a avaliacao", function()
  local _, ns = novo()
  igual(av(ns, {}).codigo, "so") igual(av(ns, { vendido = true }).codigo, "vendido") igual(av(ns, { lance = true }).codigo, "lance") igual(av(ns, { segundos = 0 }).codigo, "venceu")
  igual(av(ns, { o = { { 100, 50 }, { 120, 50 } } }).codigo, "bom") igual(av(ns, { o = { { 98, 50 } } }).codigo, "perto")
  igual(av(ns, { o = { { 20, 1 }, { 130, 90 }, { 131, 90 } } }).codigo, "bom", "um perdido barato nao conta")
  local r = av(ns, { o = { { 60, 50 }, { 90, 50 } } }) igual(r.codigo, "retirar") igual(r.sugerido, 59) igual(r.recebe, 56 * 20) igual(r.frente, 100)
  igual(av(ns, { o = { { 60, 50 } }, segundos = 3000 }).codigo, "caro", "vence logo") igual(av(ns, { o = { { 60, 50 } }, dia = 1000 }).codigo, "perto", "sai rapido")
  igual(av(ns, { o = { { 60, 50 } }, deposito = 800 }).codigo, "caro", "deposito come o ganho") igual(av(ns, { o = { { 12, 50 } } }).codigo, "caro", "vendedor paga quase igual")
  local b = av(ns, { o = { { 200, 5 }, { 210, 5 }, { 220, 5 } } }) igual(b.codigo, "barato") igual(b.amais, 94 * 20 - 50)
end)
T("anunciados: preco por unidade ou pelo total", function()
  local _, ns = novo() local U = ns.Anuncios.Unitario
  igual(U(60, 20, { 60 }), 60) igual(U(1200, 20, { 60 }), 60) igual(U(1200, 1, { 60 }), 1200) igual(U(60, 20, {}), 60) igual(U(nil, 20, {}), nil)
end)
local function meus(S, ns)
  S.meus = { { 11, 2589, 20, 100, 36000 }, { 12, 900, 1, 5000, 36000 }, { 13, 2447, 5, 50, 36000, quem = "Fulano" } }
  S.faixas[2589] = { { 60, 50 }, { 100, 45, true, minhas = 20 } } S.faixas[900] = { { 3000, 1, false, "|Hitem:900|h[Machado da Coruja]|h" }, { 5000, 1, true } }
  abrir(S) S.G.SlashCmdList.PAYDAY("anunciados") S.passar(0.1) igual(S.pediuMeus, 1) S.evento("OWNED_AUCTIONS_UPDATED")
  igual(S.buscas[1], 2589) S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 2589) igual(S.buscas[2], 900) S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900)) igual(#S.buscas, 2, "com lance nao busca")
end
T("anunciados: le, compara e mostra se vale retirar", function()
  local S, ns = novo() meus(S, ns) local l = ns.Anuncios.lista
  igual(#l, 3) igual(l[1].x.id, 11) igual(l[1].r.codigo, "retirar") igual(l[1].r.frente, 50) igual(#l[1].x.outros, 2) igual(l[1].x.outros[2].qtd, 25, "so as dos outros")
  igual(l[2].r.codigo, "so", "bonus diferente nao compete") igual(l[3].r.codigo, "lance")
  tem(S.tela(), "itens anunciados") tem(S.tela(), "VALE RETIRAR") tem(S.tela(), "Menor dos outros") tem(S.tela(), "Vence em cerca de\n10 h") tem(S.tela(), "não sei")
end)
T("anunciados: retirar pede dois apertos e so tira quando o jogo confirma", function()
  local S, ns = novo() meus(S, ns) S.custoCancelar = 7 S.apertar("PAD1") igual(#S.cancelados, 0) tem(S.tela(), "Confirmar: retirar 20x") tem(S.tela(), "paga mais")
  S.apertar("PAD1") igual(#S.cancelados, 0, "toque duplo") S.apertar("PAD2") S.passar(1) S.apertar("PAD1") igual(#S.cancelados, 0, "B desfaz") S.passar(1)
  S.apertar("PADDDOWN") S.apertar("PADDUP") S.apertar("PAD1") igual(#S.cancelados, 0, "mudar de item desfaz") S.passar(1) S.apertar("PAD1") igual(#S.cancelados, 1) igual(S.cancelados[1], 11)
  S.apertar("PAD1") igual(#S.cancelados, 1) igual(#ns.char.anuncios.itens, 3) S.evento("AUCTION_CANCELED", 99) igual(#ns.char.anuncios.itens, 3, "de outro anuncio")
  S.evento("AUCTION_CANCELED", 11) igual(#ns.char.anuncios.itens, 2) tem(S.tela(), "Retirado: 20x")
end)
T("anunciados: se o anuncio some entre os apertos, nao retira o vizinho", function()
  local S, ns = novo() meus(S, ns) S.apertar("PAD1") tem(S.tela(), "retirar 20x") table.remove(S.meus, 1) S.evento("OWNED_AUCTIONS_UPDATED") S.passar(1)
  S.apertar("PAD1") igual(#S.cancelados, 0) tem(S.tela(), "retirar 1x") S.passar(1) S.apertar("PAD1") igual(S.cancelados[1], 12)
end)
T("anunciados: sair da tela para a conferencia", function()
  local S, ns = novo() meus(S, ns) S.apertar("PAD3") S.evento("OWNED_AUCTIONS_UPDATED") igual(#S.buscas, 3) S.apertar("PADLTRIGGER")
  S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 2589) igual(#S.buscas, 3)
end)
T("anunciados: erro, vendido e custo acima do dinheiro nao retiram", function()
  local S, ns = novo() meus(S, ns) S.dinheiro = 5 S.custoCancelar = 7 S.apertar("PAD1") tem(S.tela(), "Falta dinheiro") S.custoCancelar = 0
  S.apertar("PAD1") S.passar(1) S.apertar("PAD1") S.evento("AUCTION_HOUSE_SHOW_ERROR", 8) tem(S.tela(), "recusou") igual(#ns.char.anuncios.itens, 3)
  S.meus = { { 14, 2589, 20, 100, 100, vendido = true } } S.evento("OWNED_AUCTIONS_UPDATED") S.apertar("PAD1") tem(S.tela(), "já vendeu") igual(#S.cancelados, 1)
end)
T("anunciados: guarda o que o painel anuncia e mostra longe do leilao", function()
  local S, ns = novo() S.meus = {} abrir(S) escanear(S) S.bolsa[1] = { id = 2589, n = 20 } S.evento("BAG_UPDATE_DELAYED") S.passar(1) S.faixas[2589] = { { 60, 500 } }
  S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 2589) S.passar(1) S.apertar("PAD1") S.passar(1) S.apertar("PAD1") igual(#S.posts, 1) S.evento("AUCTION_HOUSE_AUCTION_CREATED", 77)
  local x = ns.char.anuncios.itens[1] igual(x.id, 77) igual(x.preco, 59) igual(x.deposito, 20)
  S.meus = { { 77, 2589, 20, 59 * 20, 28000 } } S.evento("OWNED_AUCTIONS_UPDATED") x = ns.char.anuncios.itens[1] igual(x.preco, 59, "total vira unidade") igual(x.deposito, 20)
  S.evento("AUCTION_HOUSE_CLOSED") S.passar(1) S.G.SlashCmdList.PAYDAY("anunciados") S.passar(0.1) tem(S.tela(), "Linho") tem(S.tela(), "FALTA CONFERIR") S.apertar("PAD1") tem(S.tela(), "abra o leilão") igual(#S.cancelados, 0)
  S.salto = 9 * 3600 ns.Painel.Recarregar() tem(S.tela(), "JÁ VENCEU")
end)
T("anunciados: leilao mudo mostra a lista guardada", function()
  local S, ns = novo() abrir(S) S.G.SlashCmdList.PAYDAY("anunciados") igual(ns.Painel.Modo(), "anuncios") S.passar(11) tem(S.tela(), "não respondeu")
end)
T("abas: LT e RT dao a volta no leilao e pulam as apagadas longe dele", function()
  local S, ns = novo() abrir(S) local P = ns.Painel
  for _, m in ipairs { "ofertas", "guia", "anuncios", "fazer", "achados", "giro", "inicio", "vender" } do S.apertar("PADRTRIGGER") igual(P.Modo(), m) end
  for _, m in ipairs { "inicio", "giro", "achados", "fazer", "anuncios", "guia", "ofertas", "vender" } do S.apertar("PADLTRIGGER") igual(P.Modo(), m) end
  S.apertar("PADRSTICK") igual(P.Modo(), "ofertas") S.evento("AUCTION_HOUSE_CLOSED") S.passar(1) S.G.SlashCmdList.PAYDAY("") S.passar(0.1)
  tem(S.tela(), "Bolsa") igual(P.Modo(), "inicio") for _, m in ipairs { "vender", "guia", "anuncios", "fazer", "giro", "inicio" } do S.apertar("PADRTRIGGER") igual(P.Modo(), m) end S.apertar("PADLTRIGGER") igual(P.Modo(), "giro")
  P.IrPara("ofertas") igual(P.Modo(), "giro") tem(S.falas[#S.falas], "leilão aberto")
end)
T("abas: nomes novos, e a frase diz o que cada uma mostra", function()
  local S, ns = novo() S.G.PaydayGuiaDados = { regiao = "us", quando = S.G.time(), itens = {} } abrir(S) for _, n in ipairs { "Oportunidades\nde compra", "Profissões", "Para seu\npersonagem", "Estatísticas" } do tem(S.tela(), n) end
  for m, t in pairs { vender = "O que compensa vem primeiro", ofertas = "Itens baratos agora", guia = "Itens que vendem bem", anuncios = "se o preço ainda está bom", fazer = "Itens que você pode criar", achados = "melhores que os seus", giro = "O que mais sai" } do ns.Painel.IrPara(m) tem(S.tela(), t) end
  ns.Painel.IrPara("giro") ns.Painel.Duracao() tem(S.tela(), "O que você já vendeu") S.evento("AUCTION_HOUSE_CLOSED") S.passar(1) S.G.SlashCmdList.PAYDAY("") ns.Painel.IrPara("vender") tem(S.tela(), "dá para vender da sua bolsa")
end)
local function cheia(n, altura) -- bolsa com n itens diferentes, numa tela desta altura
  local S, ns = novo() S.tamanho = { 1366, altura } S.bolsa = {} for i = 1, n do S.itens[3000 + i] = { ("Coisa %02d."):format(i), 1, 1000 - i, 7, 5, true } S.bolsa[i] = { id = 3000 + i, n = 1 } end
  abrir(S) local P = ns.Painel S.fabrica = ns.Fabrica return S, P, S.quadros.PaydayPainel, function() local t, k = S.tela(), 0 for i = 1, n do if t:find(("Coisa %02d."):format(i), 1, true) then k = k + 1 end end return k end
end
T("lista: cresce com os itens ate onde a tela deixa, e a barra aparece quando sobra", function()
  local S, P, f, vistos = cheia(4, 1100) local menor = f.altura igual(P.barra.visivel, false)
  S, P, f, vistos = cheia(15, 1100) igual(vistos(), 15) igual(f.altura, menor + 7 * 32) igual(P.barra.visivel, false)
  S, P, f, vistos = cheia(40, 1100) igual(vistos(), 19) assert(f.altura <= 1100) S, P, f, vistos = cheia(40, 1400) igual(vistos(), 20) igual(P.barra.visivel, true) igual(P.barra.max, 40) igual(P.barra.valor, 1)
  S, P, f, vistos = cheia(40, 768) igual(vistos(), 8) igual(f.escala, 1) assert(f.altura <= 768)
end)
T("oportunidades: anuncio absurdo nao vira preco de revenda (Pelagem Arruinada)", function()
  local S, ns = novo() local O, G = ns.Ofertas, 10000
  local function ctx(hist, mais) local c = { vendedor = 5, hist = hist, nivel = 19, teto = 2 * G } for k, v in pairs(mais or {}) do c[k] = v end return c end
  local function anuncios(...) local t = {} for i, x in ipairs { ... } do t[i] = { preco = x[1], qtd = x[2] or 1 } end return t end
  igual(#O.AvaliarMercadoria(anuncios({ 2600, 4 }, { 1000100, 50 }), ctx { 99999990100 }), 0, "um vizinho so")
  igual(#O.AvaliarMercadoria(anuncios({ 2600, 4 }, { 1000100, 50 }, { 99999990100 }, { 99999990200 }), ctx { 99999990100 }), 0, "vizinhos absurdos nao contam")
  igual(#O.AvaliarMercadoria(anuncios({ 2600, 4 }, { 1000100 }, { 1000200 }, { 1000300 }), ctx { 1000100, 1000100, 1000100 }), 0, "acima de 20x, nem com historico")
  igual(#O.AvaliarMercadoria(anuncios({ 2600, 4 }), ctx({ 1000100, 1000100, 1000100 }, { uso = "Couraria", falta = 4 })), 0, "nem para usar")
  igual(#O.AvaliarMercadoria(anuncios({ 100, 60 }, { 500000, 20 }), ctx({ 1000100, 1000100 }, { teto = 5000 })), 0, "nem em parte")
  local o = O.AvaliarMercadoria(anuncios({ 100, 40 }, { 300, 5 }, { 320 }, { 340 }, { 90000 }), ctx { 400 })[1]
  igual(o.revenda, 299) igual(o.media, 320) igual(o.outros, 3) igual(o.fora, 1)
  local function itens(...) local t = {} for i, x in ipairs { ... } do t[i] = { id = i, preco = x[1], lance = x[2] } end return t end
  igual(#O.AvaliarItem(itens({ 5000 }, { 1000000 }, { 1000100 }, { 1000200 }), ctx { 1000000 }), 0, "item avulso")
  igual(O.AvaliarItem(itens({ 5000, 200 }, { 6000 }, { 6100 }, { 6200 }), ctx { 6000 })[1].tipo, "lance", "lance baixo e normal")
  -- um historico absurdo nao toma a frente das oportunidades de verdade, e a lista antiga e limpa
  ofertas(S, ns) reabrir(S, ns, 1800) for _, s in ipairs(ns.char.ofertas.itens) do if s.itemID == 2589 then s.revenda = 1000100 end end
  ns.Painel.IrPara("ofertas") for _, x in ipairs(O.lista) do assert(x.itemID ~= 2589, "absurdo salvo") end
end)
T("oportunidades: item cinza nao entra, nem pelo scan, nem pela lista salva", function()
  local function tem_id(ns, id) for _, o in ipairs(ns.Ofertas.lista) do if o.itemID == id then return true end end return false end
  local S, ns = novo() S.itens[2589][2] = 0 S.itens[900][2] = 0 ofertas(S, ns) igual(tem_id(ns, 2589), false, "scan") igual(tem_id(ns, 900), false, "lance")
  for _, id in ipairs(S.buscas) do assert(id ~= 2589 and id ~= 900, "nem gasta busca") end
  -- a lista salva por uma versao anterior perde o cinza ao abrir
  S, ns = novo() ofertas(S, ns) igual(tem_id(ns, 2589), true) reabrir(S, ns, 3 * 3600) S.itens[2589][2] = 0 ns.Painel.IrPara("ofertas") igual(tem_id(ns, 2589), false, "salva") igual(tem_id(ns, 900), true, "o resto fica")
  -- o jogo so carrega o item depois da escolha: sai na conferencia, sem buscar, e a reserva entra
  S, ns = novo() S.dinheiro = 100000 S.itens[3300] = { "Pata", 0, 50, 15, 0, true } S.itens[2589][3] = 50 S.faixas[2589] = { { 5, 40 } } abrir(S)
  local real, cego = ns.InfoItem, true ns.InfoItem = function(id) if cego and id == 3300 then return nil end return real(id) end ns.db.vendedor[3300] = 50
  S.paginas = { { linha(S, 3300, 5, 40), linha(S, 2589, 5, 40) } } S.G.SlashCmdList.PAYDAY("oportunidades") S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") S.passar(0.3) cego = false S.passar(3)
  for _ = 1, 3 do if S.buscas[#S.buscas] == 2589 then S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 2589) end S.passar(0.5) end
  for _, id in ipairs(S.buscas) do assert(id ~= 3300, "buscou cinza") end igual(tem_id(ns, 3300), false) igual(tem_id(ns, 2589), true) igual(ns.Ofertas.Ocupado(), false, "terminou")
end)
T("oportunidades: cinza nao ocupa a vaga de uma oportunidade boa", function()
  -- 35 baratos (cabem 30) e 12 equipamentos para lance (cabem 10); "tarde" = o jogo so diz depois que o 1o e cinza
  local function rodar(cinzas, tarde)
    local S, ns = novo() S.dinheiro = 1000000 local p = {}
    for i = 1, 35 do S.itens[5000 + i] = { "Barato " .. i, i <= cinzas and 0 or 1, 1000 - i, 7, 5, true } S.faixas[5000 + i] = { { 5, 40 } } p[#p + 1] = linha(S, 5000 + i, 5, 40) end
    for i = 1, 12 do S.itens[6000 + i] = { "Arma " .. i, i <= cinzas and 0 or 2, 1000 - i, 2, 7 } S.faixas[6000 + i] = { { 5000, 1, id = i } } p[#p + 1] = linha(S, 6000 + i, 5000, 1) end
    abrir(S) S.paginas = { p } local real, cego = ns.InfoItem, tarde
    ns.InfoItem = function(id) if cego and id == 5001 then return nil end return real(id) end if tarde then ns.db.vendedor[5001] = 999 end
    S.G.SlashCmdList.PAYDAY("oportunidades") S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") S.passar(0.1) cego = false
    local viu, b, l = {}, 0, 0
    for _ = 1, 60 do S.passar(1) local id = S.buscas[#S.buscas] if id and not viu[id] then viu[id] = true if id < 6000 then b = b + 1 else l = l + 1 end
      S.evento(id > 6000 and "ITEM_SEARCH_RESULTS_UPDATED" or "COMMODITY_SEARCH_RESULTS_UPDATED", id > 6000 and S.chave(id) or id) end end
    for id in pairs(viu) do assert(S.itens[id][2] > 0, "buscou cinza " .. id) end
    return b, l, ns
  end
  local b, l = rodar(0) igual(b, 30) igual(l, 10) b, l = rodar(2) igual(b, 30, "baratos") igual(l, 10, "lances") b, l = rodar(1, true) igual(b, 30, "reserva") igual(l, 10)
  local ns b, l, ns = rodar(10) igual(b, 25) igual(ns.Ofertas.baratos, 25, "aviso conta so os que valem")
end)
T("oportunidades: valores com ouro cabem numa linha so", function()
  local S, ns = novo() S.dinheiro = 9e7 ofertas(S, ns) local P, O = ns.Painel, ns.Ofertas local L = P.linhas[1] local o = ir(S, ns, "comprar", 2589)
  local function confere()
    local fim = 38 + L.nome.larg assert(fim > 38 + 60, "sobra nome: " .. L.nome.larg)
    for n, t in ipairs(L.valores) do
      assert(t.ponto[2] >= fim, "coluna " .. n .. " em cima da outra") fim = t.ponto[2] + t.larg
      igual(P.cabecalho[3 + n].ponto[2], t.ponto[2] + 12) igual(P.cabecalho[3 + n].larg, t.larg) assert(P.cabecalho[3 + n]:GetUnboundedStringWidth() <= t.larg)
      for _, l in ipairs(P.linhas) do if l:IsShown() then assert(l.valores[n]:GetUnboundedStringWidth() <= l.valores[n].larg, "nao cabe: " .. l.valores[n].texto) end end
    end
    assert(fim <= (P.quadro.larg or 900) - 30 - L.rotulo.larg) for _, l in ipairs(P.linhas) do if l:IsShown() then assert(l.rotulo:GetUnboundedStringWidth() <= l.rotulo.larg, "lucro") end end
  end
  confere() local antes = L.valores[5].larg
  local lance for _, x in ipairs(O.lista) do if x.tipo == "lance" then lance = x end end local g = lance.ganho lance.ganho = 9989898
  o.custo, o.ganho, o.media, o.vistos, o.revenda = 1997999, 9989898, 1999999, 1, 2999999 P.Desenhar() confere() assert(L.valores[5].larg > antes, "cresceu") for _, l in ipairs(P.linhas) do if l:IsShown() then assert(l.nome:GetUnboundedStringWidth() <= l.nome.larg, "nome") end end
  local larga = L.valores[5].larg o.custo, o.ganho = 800, 1440 P.Desenhar() igual(L.valores[5].larg, larga, "nao danca") lance.ganho = g
  P.IrPara("giro") igual(L.nome.larg, 520) igual(L.rotulo.larg, 156) igual(P.cabecalho[1].larg, 520) o.media, o.revenda = 61, 59 P.IrPara("ofertas") igual(L.valores[5].larg, antes, "recomeca")
end)
T("oportunidades: cada faixa que vale a pena e uma linha (Cogumelo da Floresta)", function()
  local S, ns = novo() S.dinheiro = 20000 S.itens[4604] = { "Cogumelo da Floresta", 1, 1, 0, 5, true }
  S.faixas[4604] = { { 6, 67 }, { 7, 61 }, { 8, 102 }, { 19, 32 }, { 89, 30 }, { 90, 20 }, { 100, 50 } } abrir(S)
  local d = ns.Mercado.Dados() d.hist = { [4604] = { 89, 89, 89 } } d.histQuando = S.G.time() S.paginas = { { linha(S, 4604, 6, 362) } } S.G.SlashCmdList.PAYDAY("oportunidades") S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") S.passar(1) S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 4604) S.passar(1)
  local O, D, P = ns.Ofertas, ns.Dinheiro, ns.Painel local a, b = O.lista[1], O.lista[2] igual(#O.lista, 2, "6 e 7 nao dao lucro sozinhas; 89 e 100 sao caros")
  igual(a.qtd, 230) igual(a.custo, 67 * 6 + 61 * 7 + 102 * 8) igual(a.revenda, 18, "logo abaixo do de 19") igual(O.Valores(a)[1], "até " .. D(8)) igual(b.qtd, 262) igual(b.revenda, 88) igual(O.Valores(b)[1], "até " .. D(19))
  tem(S.tela(), "230x ") tem(S.tela(), "262x ") tem(S.tela(), "leva: 67 a " .. D(6) .. ", 61 a " .. D(7) .. ", 102 a " .. D(8) .. ".") tem(S.tela(), "Menor preço agora, cada\n" .. D(6))
  P.linhas[2].scripts.OnClick(P.linhas[2]) tem(S.tela(), "32 a " .. D(19)) S.apertar("PAD1") igual(S.cotou[2], 262) S.evento("COMMODITY_PRICE_UPDATED", 9, b.custo) S.passar(1) S.apertar("PAD1") igual(#S.compras, 1)
  -- depois da compra, as linhas do item sao conferidas de novo
  local n = #S.buscas S.faixas[4604] = { { 89, 30 }, { 90, 20 }, { 100, 50 } } S.evento("COMMODITY_PURCHASE_SUCCEEDED") tem(S.tela(), "Comprado: 262x") igual(#O.lista, 0, "levou todas as faixas") S.passar(0.5) igual(#S.buscas, n + 1) S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 4604) S.passar(1) igual(#O.lista, 0) tem(S.tela(), "Comprado: 262x")
end)
T("oportunidades: a faixa que passa do ouro aparece em vermelho, e a compra dela nao sai", function()
  for _, dinheiro in ipairs { 20000, 1700 } do -- o ouro muda depois da conferencia ou ja era pouco nela
    local S, ns = novo() S.dinheiro = dinheiro S.itens[4604] = { "Cogumelo da Floresta", 1, 1, 0, 5, true }
    S.faixas[4604] = { { 6, 67 }, { 7, 61 }, { 8, 102 }, { 19, 32 }, { 89, 30 }, { 90, 20 }, { 100, 50 } } abrir(S)
    local d = ns.Mercado.Dados() d.hist = { [4604] = { 89, 89, 89 } } d.histQuando = S.G.time() S.paginas = { { linha(S, 4604, 6, 362) } } S.G.SlashCmdList.PAYDAY("oportunidades") S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") S.passar(1) S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 4604) S.passar(1)
    local O, P, D = ns.Ofertas, ns.Painel, ns.Dinheiro S.dinheiro = 1700 S.evento("PLAYER_MONEY") igual(#O.lista, 2) local a, b = O.lista[1], O.lista[2]
    igual(a.max, 230) igual(a.qtd, 230, "a compra que da lucro") tem(S.tela(), "Só isso não dá lucro") igual(b.qtd, 262) igual(b.custo, 2253)
    P.linhas[2].scripts.OnClick(P.linhas[2]) tem(S.tela(), "|cffff6060" .. D(2253) .. "|r") tem(S.tela(), "faltam " .. D(553) .. ". Hoje você compra até 232.") tem(S.tela(), "a escolha é sua")
    S.cotou = nil S.apertar("PAD1") igual(S.cotou, nil) tem(S.tela(), "Falta dinheiro") if dinheiro == 1700 then igual(b.confianca, "fraca") end
    S.dinheiro = 1000 S.evento("PLAYER_MONEY") igual(#O.lista, 0, "149 de 230 nao da lucro vendendo ja")
  end
end)
T("oportunidades: faixas demais viram no maximo 5, com a que rende mais", function()
  local _, ns = novo() local t, p = {}, 10 for i = 1, 9 do t[i] = { p, 10 } p = p * 2 end for i = 10, 12 do t[i] = { p, 10 } end
  local r = ns.Ofertas.AvaliarMercadoria(an(t), ctx { hist = { p, p, p }, teto = 1e6 }) igual(#r, 5) for i = 2, 5 do assert(r[i].ganho >= r[i - 1].ganho * 1.25) end igual(#r[5].niveis, 9)
end)
T("oportunidades: item avulso conta unidades, nao linhas do leilao (Molde: Kit de Armadura)", function()
  local _, ns = novo() local O = ns.Ofertas local function kit(...) local t = {} for i, x in ipairs { ... } do t[i] = { id = i, preco = x[1], vezes = x[2] } end return t end
  local molde = kit({ 7279, 10 }, { 7280, 1 }, { 30099, 28 }, { 30100, 2 }, { 30200, 3 }, { 40200, 2 })
  igual(#O.AvaliarItem(molde, ctx { teto = 7000, nivel = 19 }), 0, "nem um")
  igual(#O.AvaliarItem(molde, ctx { teto = 23219, nivel = 19, hist = { 7279, 7279, 7279 } }), 0, "o normal e barato")
  local r = O.AvaliarItem(molde, ctx { teto = 23219, nivel = 19 }) igual(#r, 2, "aparece, como aposta") igual(r[1].sobra, 8) igual(r[1].confianca, "fraca") igual(r[1].revenda, 30098) r[1].link = "x" tem(O.Detalhe(r[1]), "Ainda sobram 8 baratos")
  local h3 = { 30000, 30000, 30000 } igual(O.AvaliarItem(molde, ctx { teto = 23219, nivel = 19, hist = h3 })[1].confianca, "fraca") igual(O.AvaliarItem(molde, ctx { teto = 90000, nivel = 19, hist = h3 })[1].confianca, "boa")
  r = O.AvaliarItem(molde, ctx { teto = 90000, nivel = 19 }) igual(#r, 2) igual(r[1].custo, 7279) igual(r[1].disponiveis, 10) igual(r[1].iguais, 10) igual(r[1].sobra, nil) igual(r[1].revenda, 30098) igual(r[1].outros, 35) igual(r[1].fora, 0)
  igual(r[2].custo, 7280) igual(r[2].disponiveis, 1) igual(r[2].iguais, 10) igual(O.Quantos(r[1]), "1 de 10: ") igual(O.Quantos(r[2]), "") r[1].link = "x" tem(O.Detalhe(r[1]), "Há mais 10") tem(O.Detalhe(r[1]), "compre todos")
  igual(#O.AvaliarItem(kit({ 100, 31 }, { 1000, 3 }), ctx { hist = { 1000, 1000 } }), 0, "o preco caiu") igual(#O.AvaliarItem(kit({ 100, 9 }, { 200, 1 }, { 1000, 3 }), ctx { teto = 150, hist = { 1000, 1000 } }), 1, "a de 200 passa do ouro e aparece") igual(O.AvaliarItem(kit({ 100, 9 }, { 200, 1 }, { 1000, 3 }), ctx { teto = 150, hist = { 1000, 1000 } })[1].minimo, 100)
  igual(O.AvaliarItem(kit({ 100, 3 }), ctx { teto = 100, vendedor = 500 })[1].confianca, "certo", "o vendedor compra de qualquer jeito")
end)
T("oportunidades: item avulso em varias linhas; a compra aceita outro anuncio igual e confere de novo", function()
  local S, ns = novo() S.itens[900][3] = 9000 S.dinheiro = 90000 ofertas(S, ns) local O = ns.Ofertas S.evento("AUCTION_HOUSE_CLOSED")
  S, ns = novo() S.itens[900][3] = 9000 O = ns.Ofertas local cria = ofertas
  local antes = S.faixas cria(S, ns) S.faixas[900] = { { 400, 3, id = 72 }, { 450, 1, id = 73 } } ns.Ofertas.Procurar(true) S.passar(0.5) S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") S.passar(1)
  for _ = 1, 4 do local id = S.buscas[#S.buscas] S.evento(id == 900 and "ITEM_SEARCH_RESULTS_UPDATED" or "COMMODITY_SEARCH_RESULTS_UPDATED", id == 900 and S.chave(900) or id) S.passar(0.5) end
  local l = {} for _, o in ipairs(O.lista) do if o.itemID == 900 then l[#l + 1] = o end end igual(#l, 2) igual(l[1].custo, 400) igual(l[2].custo, 450) igual(l[1].chave, "oferta:900:comprar") igual(l[2].chave, "oferta:900:comprar:2") tem(S.tela(), "1 de 3: ")
  for i, o in ipairs(O.lista) do if o == l[1] then ns.Painel.linhas[i].scripts.OnClick(ns.Painel.linhas[i]) end end
  S.faixas[900][1].id = 80 S.apertar("PAD1") S.passar(0.5) S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900)) tem(S.tela(), "comprar 1x") S.passar(1) S.apertar("PAD1") igual(S.compras[1][1], 80, "outro igual") igual(S.compras[1][2], 400)
  S.faixas[900][1][2] = 2 S.evento("AUCTION_HOUSE_PURCHASE_COMPLETED", 80) S.passar(0.5) S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900)) S.passar(1) tem(S.tela(), "1 de 2: ") tem(S.tela(), "Comprado: 1x")
end)
local function questie(S, quem)
  S.G.GetLibQuestieDB = function(c, nome) S.contrato = c .. nome return { Item = { Get = function(id, k) return k == "vendors" and quem[id] or nil end }, Npc = { Get = function(n, k) return k == "friendlyToFaction" and ({ "A", "H", "AH" })[n] or nil end } } end
end
local function npcs(a, b, c) local t = {} for i, n in ipairs({ a, b, c }) do for _ = 1, n do t[#t + 1] = i end end return t end
local function visivel(S, ns, id) for _, l in ipairs(ns.Painel.linhas) do if l:IsShown() and l.item and l.item.itemID == id then return l end end end
T("oportunidades: o que NPC vende so aparece com o campo marcado", function()
  local S, ns = novo() questie(S, { [2589] = npcs(1, 1, 1), [2447] = npcs(4, 0, 0) }) S.itens[2589][3] = 0 ofertas(S, ns) local O, P, F = ns.Ofertas, ns.Painel, ns.Painel.filtro
  igual(S.contrato, "6Payday") igual(O.Vendedores(2589), 2, "da Horda") igual(O.Vendedores(2447), nil, "so da Alianca") igual(O.Vendedores(900), nil)
  local o for _, x in ipairs(O.lista) do if x.itemID == 2589 then o = x end end assert(o, "conferido mesmo escondido") assert(not visivel(S, ns, 2589), "comeca desmarcado") igual(F.marcado, false) igual(F.texto.texto, "Mostrar itens vendidos por NPCs (1)")
  F.scripts.OnClick(F) local l = visivel(S, ns, 2589) assert(l, "marcado") igual(F.marcado, true) igual(F.texto.texto, "Mostrar itens vendidos por NPCs") igual(l.npc.texto, "NPC") igual(l.nome.texto:find("NPC", 1, true), nil) ir(S, ns, "comprar", 2589) tem(S.tela(), "2 vendedores do jogo (NPC) vendem este item. Não sei o preço")
  S.apertar("PAD4") assert(not visivel(S, ns, 2589), "Y desmarca") O.lista = { o } P.Recarregar() tem(S.tela(), "1 item escondido") P.IrPara("vender") igual(F:IsShown(), false)
end)
T("oportunidades: a loja aberta tambem conta como NPC, com ou sem quantidade fixa", function()
  for _, fixo in ipairs({ false, true }) do
    local S, ns = novo() S.itens[2589][3] = 0 S.loja = { { 2589, 25, 1, fixo and 3 or -1 } } S.evento("MERCHANT_SHOW") igual(ns.db.loja[2589], not fixo and 25 or nil) igual(ns.db.limitado[2589], fixo and 25 or nil)
    ofertas(S, ns) assert(not visivel(S, ns, 2589)) ns.Painel.Duracao() ir(S, ns, "comprar", 2589) tem(S.tela(), fixo and "em quantidade fixa: lá acaba" or "dificilmente alguém paga mais que isso")
  end
end)
T("oportunidades: sem Questie, ou com ele quebrado, nada some", function()
  for _, f in ipairs({ function() return nil, "versao" end, function() error("x") end, function() return {} end }) do local S, ns = novo() S.G.GetLibQuestieDB = f igual(ns.Ofertas.Vendedores(2589), nil) igual(ns.Ofertas.Escondida({ itemID = 2589, confianca = "boa", revenda = 50 }), false) end
end)
T("oportunidades: a janela alarga ate o nome caber e volta", function()
  local S, ns = novo() S.tamanho = { 1365, 768 } ofertas(S, ns) local P, o = ns.Painel, ns.Ofertas.lista[1] o.link, o.info.nome = nil, ("n"):rep(48) P.Desenhar()
  local L = P.linhas[1] assert(P.quadro.larg > 900 and P.quadro.larg <= 1365, tostring(P.quadro.larg)) igual(L.larg, P.quadro.larg - 24) assert(L.nome:GetUnboundedStringWidth() <= L.nome.larg, "nome cabe")
  o.info.nome = ("n"):rep(300) P.Desenhar() assert(P.quadro.larg <= 1365, "nao passa da tela") P.IrPara("vender") igual(P.quadro.larg, 960)
end)
local function comprar(S, id, custo, avulso) S.apertar("PAD1") if avulso then S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(id)) else S.evento("COMMODITY_PRICE_UPDATED", 20, custo) end S.passar(1) S.apertar("PAD1") end
local function doItem(ns, id) local t = {} for _, o in ipairs(ns.Ofertas.lista) do if o.itemID == id and o.tipo == "comprar" then t[#t + 1] = o end end return t end
T("oportunidades: o que foi comprado sai da lista na hora", function()
  local S, ns = novo() ofertas(S, ns) local o = ir(S, ns, "comprar", 2589) S.apertar("PADLSHOULDER") igual(o.qtd, 35) comprar(S, 2589, 700) igual(o.max, 40, "so depois de confirmado")
  S.evento("COMMODITY_PURCHASE_SUCCEEDED") igual(o.max, 5) igual(o.qtd, 5) igual(o.custo, 100) tem(S.tela(), "5x ") igual(#doItem(ns, 2589), 1)
  local salvo for _, x in ipairs(ns.char.ofertas.itens) do if x.itemID == 2589 then salvo = x end end igual(salvo.max, 5, "salva para a proxima vez")
  S.passar(9) igual(doItem(ns, 2589)[1], o, "sem resposta, nao volta o que comprei") igual(o.max, 5) igual(o.antiga, nil)
  comprar(S, 2589, 100) S.evento("COMMODITY_PURCHASE_SUCCEEDED") igual(#doItem(ns, 2589), 0, "comprou tudo")
  S, ns = novo() ofertas(S, ns) o = ir(S, ns, "comprar", 2589) comprar(S, 2589, 800) S.evento("COMMODITY_PURCHASE_FAILED") igual(o.max, 40, "falhou: nada muda")
end)
T("oportunidades: comprar uma faixa desconta das outras do mesmo item", function()
  local S, ns = novo() ofertas(S, ns) local o, O = ir(S, ns, "comprar", 2589), ns.Ofertas
  local g = { itemID = 2589, tipo = "comprar", confianca = "boa", grupo = o.grupo, faixa = 2, chave = o.grupo .. ":2", info = o.info, link = o.link, custo = 1300, qtd = 60, max = 60, ganho = 1, revenda = 59, unidade = 56, scans = 3, vistos = 3, visto = o.visto, niveis = { { preco = 20, qtd = 40 }, { preco = 25, qtd = 20 } } }
  table.insert(O.lista, 2, g) ns.Painel.Recarregar() comprar(S, 2589, 800) S.evento("COMMODITY_PURCHASE_SUCCEEDED")
  igual(#doItem(ns, 2589), 1) igual(doItem(ns, 2589)[1], g) igual(g.max, 20) igual(#g.niveis, 1) igual(g.niveis[1].preco, 25) igual(g.faixa, 1) igual(g.chave, o.grupo) igual(g.custo, 25 * g.qtd)
end)
T("oportunidades: item avulso comprado diminui os disponiveis e depois some", function()
  local S, ns = novo() S.itens[900][3] = 9000 ofertas(S, ns) local o for _, x in ipairs(ns.Ofertas.lista) do if x.itemID == 900 and x.tipo == "comprar" then o = x end end assert(o, "sem avulso")
  o.disponiveis, o.iguais = 2, 1 ir(S, ns, "comprar", 900) comprar(S, 900, 400, true) S.evento("AUCTION_HOUSE_PURCHASE_COMPLETED", o.leilao) igual(o.disponiveis, 1) igual(o.iguais, 0) igual(doItem(ns, 900)[1], o)
  S.passar(9) ir(S, ns, "comprar", 900) comprar(S, 900, 400, true) S.evento("AUCTION_HOUSE_PURCHASE_COMPLETED", o.leilao) igual(#doItem(ns, 900), 0)
end)
local COURO = { { preco = 33, qtd = 34 }, { preco = 34, qtd = 28 }, { preco = 36, qtd = 1900 }, { preco = 37, qtd = 10301 }, { preco = 38, qtd = 4184 }, { preco = 40, qtd = 12119 } }
T("preco: fica abaixo da primeira quantidade grande, nao do menor (Couro Leve)", function()
  local _, ns = novo() local M = ns.Mercado local function f(t, dia) local r = {} for i, x in ipairs(t) do r[i] = { preco = x[1], qtd = x[2], meu = x.meu } end return M.Sugerir(r, dia) end
  local p, total, frente, meu, q = M.Sugerir(COURO) igual(p, 35) igual(total, 28566) igual(frente, 62) igual(meu, nil) igual(q, 1900) igual(M.Sugerir(COURO, 200), 35, "vende bem") igual(M.Sugerir(COURO, 100), 32, "62 demoram mais de meio dia")
  igual(f { { 36, 1900 }, { 37, 10301 } }, 35, "ja ha muito no menor") igual(f { { 33, 60 }, { 36, 599 }, { 37, 3000 } }, 32, "nao e grande") igual(f { { 33, 60 }, { 36, 600 }, { 37, 3000 } }, 35)
  igual(f { { 33, 60 }, { 36, 700 } }, 32, "60 e mais de 5%") igual(f { { 33, 30 }, { 36, 1900, meu = true }, { 37, 9000 } }, 36, "nao concorre comigo") igual(f { { 10, 20 }, { 10, 20 }, { 12, 399 }, { 13, 2000 } }, 9, "soma o mesmo preco") igual(f { { 33, 10 }, { 36, 60 }, { 36, 60 }, { 37, 700 } }, 35, "dois anuncios do mesmo preco contam juntos")
  igual(ns.Milhar(28566), "28.566") igual(ns.Milhar(100), "100") igual(ns.Milhar(1234567), "1.234.567")
  local r = ns.Anuncios.Avaliar({ preco = 35, qtd = 10, outros = COURO, vendedor = 1, nivel = 1 }) igual(r.codigo, "bom", "Anunciados nao manda baixar")
end)
T("preco: o card de Vender explica a quantidade grande", function()
  local S, ns = novo() S.bolsa = { { id = 2589, n = 20 } } S.faixas[2589] = {} for i, x in ipairs(COURO) do S.faixas[2589][i] = { x.preco, x.qtd } end
  abrir(S) S.passar(0.5) S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 2589) S.passar(0.5) tem(S.tela(), "Preço, cada\n" .. ns.Dinheiro(35)) tem(S.tela(), "1.900 a " .. ns.Dinheiro(36) .. ". Na sua frente, só 62 mais baratas")
end)
T("oportunidades: a revenda usa a mesma conta das quantidades", function()
  local _, ns = novo() local O = ns.Ofertas local p, _, _, _, _, _, frente = O.Revenda(COURO, { 40, 40, 40 }) igual(p, 35) igual(frente, 62) p, _, _, _, _, _, frente = O.Revenda(COURO, { 30, 30, 30 }) igual(p, 30, "o historico ainda limita") igual(frente, nil)
  igual(O.Revenda(COURO, { 40, 40, 40 }, 100), 32) local t = { { preco = 10, qtd = 50 } } for i, x in ipairs(COURO) do t[i + 1] = x end
  local o = O.AvaliarMercadoria(t, ctx { hist = { 40, 40, 40 }, teto = 5000, nivel = 1 })[1] igual(o.qtd, 50) igual(o.revenda, 35) igual(o.frente, 62) o.link, o.itemID = "x", 2589 tem(O.Detalhe(o), "62 ficam mais baratas na sua frente")
end)
T("vender: menor, mediana, maior e sugerido de cada item da lista, sem escolher um por um", function()
  local S, ns = novo() pronto(S) local P, D = ns.Painel, ns.Dinheiro
  local function l(id) for _, x in ipairs(P.linhas) do if x.visivel ~= false and x.item and x.item.itemID == id then return x.valores[1].texto .. ";" .. x.valores[2].texto .. ";" .. x.valores[3].texto .. ";" .. x.valores[4].texto end end end
  igual(l(2589), D(60) .. ";...;...;...") S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900)) igual(l(900), D(2500) .. ";" .. D(2500) .. ";" .. D(2600) .. ";" .. D(2499)) igual(#S.buscas, 1)
  S.parcial = true S.apertar("PAD1") S.passar(2) igual(#S.buscas, 1, "armado: nao ocupa o leilao") S.apertar("PAD2") S.passar(0.6) igual(#S.buscas, 2)
  for _ = 1, 4 do local id = S.buscas[#S.buscas] local m = S.itens[id][6] S.evento(m and "COMMODITY_SEARCH_RESULTS_UPDATED" or "ITEM_SEARCH_RESULTS_UPDATED", m and id or S.chave(id)) S.passar(0.6) end
  igual(l(2589), D(58) .. ";" .. D(60) .. "+;" .. D(60) .. "+;" .. D(57)) local n = #S.buscas S.passar(5) igual(#S.buscas, n, "cada item uma vez") igual(l(903):match(";(.*)"), "-;-;-", "ninguem anuncia")
  local L = P.linhas[1] local fim = 38 + L.nome.larg for i = 1, 4 do local v = L.valores[i] assert(v.ponto[2] >= fim, "coluna em cima da outra") fim = v.ponto[2] + v.larg for _, x in ipairs(P.linhas) do if x:IsShown() then assert(x.valores[i]:GetUnboundedStringWidth() <= v.larg, "nao cabe") end end end
  igual(P.linhas[1].preco.texto, "") S.passar(600) P.Desenhar() S.passar(0.6) igual(#S.buscas, n + 1, "depois de 10 minutos confere de novo")
end)
T("vender: a mediana conta unidades, nao anuncios", function()
  local _, ns = novo() local Md = ns.Mercado.Mediana igual(Md(COURO), 38) igual(Md({ { preco = 10, qtd = 1 }, { preco = 20, qtd = 1 }, { preco = 90, qtd = 1000 } }), 90)
  igual(Md({ { preco = 10, qtd = 5 }, { preco = 20, qtd = 5 } }), 10, "metade exata") igual(Md({}), nil)
end)
T("vender: sem resposta mostra ?, e um scan novo apaga o sugerido velho", function()
  local S, ns = novo() pronto(S) S.passar(13) local v = ns.Mercado.Vivo(ns.LerBolsa()[1]) local function l(id) for _, x in ipairs(ns.Painel.linhas) do if x.item and x.item.itemID == id then return x.valores[2].texto end end end
  igual(l(900), "?") S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900)) escanear(S) igual(l(900), "...")
end)
T("oportunidades: o card diz o maior preco de agora", function()
  local S, ns = novo() ofertas(S, ns) local o = ir(S, ns, "comprar", 2589) local m = 0 for _, x in ipairs(S.faixas[2589]) do m = math.max(m, x[1]) end igual(o.maior, m) tem(S.tela(), "Maior preço agora, cada: " .. ns.Dinheiro(m) .. ".")
end)
T("oportunidades: o lucro usa o preco que vende agora (Vinha Selvagem)", function()
  local _, ns = novo() local O = ns.Ofertas
  local vinha = an { { 129, 78 }, { 130, 239 }, { 134, 144 }, { 143, 3756 }, { 300, 1000 }, { 400, 1500 }, { 944, 3000 } }
  local o = O.AvaliarMercadoria(vinha, ctx { hist = { 900, 900, 900 }, teto = 7500, nivel = 19 })[1] igual(o.max, 4217) igual(o.revenda, 299)
  igual(O.Vale(o, 7500), false, "58 de 4217") igual(O.Vale(o, 1e7), true) o.link, o.itemID = "x", 8153 O.Sugerir(o, 1e7) igual(o.qtd, 4217)
  igual(O.SemPerder(130, 1), 137) igual(O.SemPerder(1300, 10), 137) igual(O.SemPerder(1, 100), 2) tem(O.Detalhe(o), "Para não perder, venda a partir de " .. ns.Dinheiro(O.SemPerder(o.custo, o.qtd)))
end)
T("oportunidades: deposito da mercadoria aparece; do item avulso, digo que nao sei", function()
  local S, ns = novo() ofertas(S, ns) ir(S, ns, "comprar", 2589) tem(S.tela(), "Depósito para anunciar por ") tem(S.tela(), "horas: " .. ns.Dinheiro(40) .. ". Volta se vender") igual(ns.Ofertas.Deposito({ itemID = 900, qtd = 1 }), nil)
  tem(ns.Ofertas.Detalhe({ link = "x", itemID = 900, tipo = "comprar", confianca = "boa", custo = 100, qtd = 1, max = 1, ganho = 50, revenda = 160 }), "O depósito não está na conta")
end)
T("oportunidades: item avulso com muitos iguais que o ouro nao compra sai da lista", function()
  local _, ns = novo() local O = ns.Ofertas local o = { custo = 100, qtd = 1, max = 1, revenda = 900, tipo = "comprar", iguais = 9, resto = 30, muro = 20 }
  igual(O.Vale(o, 500), false) igual(O.Vale(o, 1000), true, "compra os 10") igual(O.Vale(o, 900), true, "sobra 1 de 31") o.muro = 9 igual(O.Vale(o, 900), false) igual(O.Vale(o, 99), false)
end)
T("oportunidades: sem lucro agora, a aba explica por que esta vazia", function()
  local S, ns = novo() S.dinheiro = 20000 abrir(S) local d = ns.Mercado.Dados() d.hist = { [2589] = { 60, 60, 61 } } d.histQuando = S.G.time() S.paginas = { { linha(S, 2589, 20, 9000) } } S.G.SlashCmdList.PAYDAY("oportunidades")
  S.faixas[2589] = { { 20, 4000 }, { 60, 1000 }, { 61, 100 }, { 62, 100 } } S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") S.passar(1) S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 2589) S.passar(1)
  igual(#ns.Ofertas.lista, 0) tem(S.tela(), "Nada dá lucro agora com o seu ouro. 1 item barato ficou de fora")
end)
T("oportunidades: a linha mostra cada um, total e por quanto vender; mudar a quantidade muda o total", function()
  local S, ns = novo() ofertas(S, ns) local o = ir(S, ns, "comprar", 2589) local D, V = ns.Dinheiro, ns.Ofertas.Valores
  local function linha() for _, x in ipairs(S.textos) do if x.texto:find("^%d+x ") then return x.texto end end end
  igual(table.concat(V(o), "|"), D(20) .. "|" .. D(800) .. "|" .. D(60) .. "|" .. D(o.revenda) .. "|" .. D(800 + o.ganho) .. "|não sei") tem(linha(), "40x ") tem(S.tela(), D(20) .. "\n" .. D(800) .. "\n" .. D(60) .. "\n" .. D(o.revenda) .. "\n" .. D(800 + o.ganho))
  S.apertar("PADLSHOULDER") igual(V(o)[1], D(20)) igual(V(o)[2], D(700)) igual(V(o)[5], D(math.floor(o.revenda * 0.95) * 35)) tem(linha(), "35x ")
  local v = V { custo = 30, qtd = 3, ganho = 45, confianca = "certo", vendedor = 25, media = 40, vistos = 2 } igual(v[3], D(40)) igual(v[4], D(25)) igual(v[5], D(75))
  v = V { custo = 30, qtd = 3, ganho = 45, confianca = "usar", unidade = 25, normal = 25, vistos = 2 } igual(v[3], "não sei") igual(v[4], "é para usar") igual(v[5], "") igual(V({ custo = 30, qtd = 1, ganho = 5, revenda = 40, varia = true, media = 40 })[3], "varia")
  S.bolsa = { { id = 2589, n = 7 }, { id = 2447, n = 3 }, { id = 900, n = 1 } } ns.Painel.IrPara("vender") tem(S.tela(), " x7") assert(not S.tela():find(D(20) .. "\n" .. D(700), 1, true)) igual(linha(), nil, "nao sobra nas outras abas")
end)
T("lista: o mouse na linha abre a janelinha do item, que some e acompanha a rolagem", function()
  local S, P = cheia(40, 768) local G, L = S.G.GameTooltip, P.linhas S.controle = false P.Desenhar()
  L[8].scripts.OnEnter(L[8]) igual(G.oque, "bolsa 0 8") for _ = 1, 8 do P.Mover(1) end igual(G.oque, "bolsa 0 9", "acompanha") L[8].scripts.OnLeave(L[8]) igual(G.dono, nil)
  L[1].scripts.OnEnter(L[1]) P.quadro:Hide() igual(G.dono, nil, "fechou o painel") S.controle = true P.Abrir() L[1].scripts.OnEnter(L[1]) igual(G.dono, nil, "controle usa o card")
  local ns S, ns = novo() ofertas(S, ns) S.controle = false ns.Painel.Desenhar() L = ns.Painel.linhas L[1].scripts.OnEnter(L[1]) tem(S.G.GameTooltip.oque, "item:" .. ns.Ofertas.lista[1].itemID)
  ns.char.vendas.itens.Coisa = { qtd = 2, vezes = 1, recebido = 50, ultima = 1 } ns.Painel.IrPara("giro") ns.Painel.Duracao() L[1].scripts.OnEnter(L[1]) igual(S.G.GameTooltip.dono, nil, "sem link, sem janelinha")
end)
T("lista: Profissoes fica no tamanho menor, com rolagem", function()
  local S, P, f = cheia(15, 1100) local grande, F = f.altura, P.barra
  local itens = {} for i = 1, 30 do itens[i] = { chave = "f" .. i, itemID = 2589, info = { nome = "Receita " .. i }, total = 1, codigo = "nao" } end
  S.fabrica.Lista, S.fabrica.Cartao = function() return itens end, function() return { nome = "x", frase = "" } end
  P.IrPara("fazer") igual(f.altura, grande - 7 * 32) igual(F.visivel, true) igual(F.max, 30) P.IrPara("vender") igual(f.altura, grande)
end)
T("lista: a barra, a roda e o controle andam juntos", function()
  local S, P, f = cheia(40, 768) S.apertar("PADDDOWN") igual(P.barra.valor, 2) f.scripts.OnMouseWheel(f, -1) igual(P.barra.valor, 3) for _ = 1, 5 do f.scripts.OnMouseWheel(f, 1) end igual(P.barra.valor, 1, "roda para no comeco")
  P.barra.scripts.OnValueChanged(P.barra, 40, false) igual(P.barra.valor, 1, "so o jogador muda") P.barra.scripts.OnValueChanged(P.barra, 40, true) igual(P.barra.valor, 40) tem(S.tela(), "Coisa 40.") igual(select(2, S.tela():gsub("Coisa 40%.", "")), 2, "na lista e no card")
end)
T("lista: texto longo faz o card crescer sobre a lista, sem mudar a janela nem perder o escolhido", function()
  local S, P, f = cheia(40, 768) local antes = f.altura for _ = 1, 8 do S.apertar("PADDDOWN") end S.alturaTexto = 80 P.Desenhar() igual(f.altura, antes) S.apertar("PADDDOWN") igual(select(2, S.tela():gsub("Coisa 10%.", "")), 2, "na lista e no card") igual(P.barra.altura < 9 * 32, true)
end)
T("lista: cada aba tem cabecalho, e lista vazia nao", function()
  local function topo(ns) local t = {} for i, x in ipairs(ns.Painel.cabecalho) do t[i] = x.texto end return table.concat(t, "|") end
  local S, ns = novo() abrir(S) igual(topo(ns), "||||||||") S, ns = novo() pronto(S) igual(topo(ns), "Item e quantidade||Sugestão|Menor preço|Mediana|Maior preço|Valor sugerido||")
  S, ns = novo() ofertas(S, ns) local o = ir(S, ns, "comprar", 2589) igual(topo(ns), "Quantidade e item||Lucro estimado|Preço, cada|Você paga|Média, cada|Vender, cada|Você recebe|Saída estimada") tem(S.tela(), "Não é garantido") tem(S.tela(), "~" .. ns.Dinheiro(o.ganho))
  local d = ns.Mercado.Dados() d.saida = { [2589] = { 100, 3 } } d.saidaHoras = 24 ns.Painel.IrPara("giro") igual(topo(ns), "Item|Menor preço, cada|Saída estimada||||||")
  ns.char.vendas.itens.Linho = { qtd = 2, vezes = 1, recebido = 50, ultima = 1 } ns.Painel.Duracao() igual(topo(ns), "Item|Você recebeu, total|Quantidade||||||")
  local R = ns.Ofertas.Rotulo igual(R { tipo = "comprar", confianca = "certo", ganho = 5 }, "CERTO +" .. ns.Dinheiro(5)) igual(R { tipo = "lance", confianca = "fraca", ganho = 5 }, "LANCE ~" .. ns.Dinheiro(5)) igual(R { tipo = "lance", confianca = "certo", ganho = 5 }, "LANCE +" .. ns.Dinheiro(5))
  S, ns = novo() meus(S, ns) igual(topo(ns), "Item e quantidade|Seu preço, cada|Situação||||||")
end)
T("abas: passar rapido nao gasta consulta, parar nela procura", function()
  local S, ns = novo() abrir(S) S.passar(2) S.pediuMeus, S.mandou = 0, nil
  for _ = 1, 2 do S.apertar("PADRTRIGGER") S.passar(0.1) end S.apertar("PADLTRIGGER") S.passar(0.1) igual(ns.Painel.Modo(), "ofertas") igual(S.pediuMeus, 0) igual(S.mandou, nil) tem(S.tela(), "Abrindo")
  S.passar(0.15) igual(S.mandou, nil, "a espera conta da ultima troca")
  S.passar(0.5) igual(S.mandou, "browse") S.apertar("PADRTRIGGER") igual(ns.Painel.Modo(), "guia")
end)
T("abas: trocar desfaz o que esperava o segundo aperto", function()
  local S, ns = novo() pronto(S) S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900), nil) S.apertar("PAD1") tem(S.tela(), "confirmar") tem(S.tela(), "cancelar")
  S.apertar("PADRTRIGGER") igual(ns.Painel.Armado(), false) S.apertar("PADLTRIGGER") igual(ns.Painel.Armado(), false) S.passar(1) S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900), nil) S.apertar("PAD1") igual(#S.posts, 0)
end)
local function visiveis(S) local t = {} for _, b in ipairs(S.mouse) do if b.visivel then t[#t + 1] = b.texto end end return table.concat(t, ",") end
T("abas: no mouse, so os botoes que valem em cada uma", function()
  local S, ns = novo() S.controle = false abrir(S) local P = ns.Painel
  igual(visiveis(S), "Anunciar,Escanear,Preço -,Preço +,Qtd -,Qtd +,Duração") P.IrPara("anuncios") igual(visiveis(S), "Retirar,Conferir") P.IrPara("giro") igual(visiveis(S), "Escanear,Mudar ordem,Suas vendas")
  P.IrPara("ofertas") igual(visiveis(S), "Comprar,Escanear,Qtd -,Qtd +") P.IrPara("achados") igual(visiveis(S), "Favorito,Procurar") S.evento("AUCTION_HOUSE_CLOSED") P.IrPara("giro") igual(visiveis(S), "Mudar ordem,Suas vendas")
end)
T("abas: pegar o controle com o painel aberto troca botoes por dicas", function()
  local S, ns = novo() S.controle = false pronto(S) igual(S.binds.PAD1, nil) S.controle = true S.evento("INPUT_DEVICE_INTERFACE_TRANSITION", 1, 0) S.passar(0.1)
  assert(S.binds.PAD1) igual(visiveis(S), "") tem(S.tela(), "anunciar")
end)
T("dicas: cabem na largura com letra 18 e icone 28", function()
  local S, ns = novo() abrir(S)
  for _, icones in ipairs { false, true } do
    S.G.InputIconTextureSetUtility = icones and { GetNormalActiveInputIconButtonTexture = function() return "x" end } or nil
    for _, m in ipairs { "vender", "anuncios", "giro", "fazer", "guia", "ofertas", "achados" } do for _, l in ipairs { true, false } do
      for _, linha in ipairs { ns.Controle.Dicas({ modo = m, leilao = l, item = true, varios = true }) } do
        local n linha, n = linha:gsub("|A.-|a", "") linha = linha:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local larg = n * 28 + select(2, linha:gsub("[^\128-\191]", "")) * 10 assert(larg <= 868, m .. ": " .. larg)
      end end end
  end
end)
T("painel encolhe para caber numa tela baixa", function()
  local S, ns = novo() abrir(S) igual(S.quadros.PaydayPainel.escala, 1) S.apertar("PAD2") S.tamanho = { 800, 1000 } S.apertar("PADLSTICK") assert(S.quadros.PaydayPainel.escala * 960 <= 800, "largura") S.apertar("PAD2") S.tamanho = { 1000, 500 } S.apertar("PADLSTICK") assert(S.quadros.PaydayPainel.escala * S.quadros.PaydayPainel.altura <= 500)
end)
T("anunciados: scan para a conferencia e ela volta depois", function()
  local S, ns = novo() meus(S, ns) S.pediuMeus = 0 S.apertar("PAD3") igual(ns.Mercado.Varrendo(), nil) igual(S.pediuMeus, 1, "na tela, escanear confere")
  S.evento("OWNED_AUCTIONS_UPDATED") igual(#S.buscas, 3) ns.Mercado.Escanear() S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 2589) igual(#S.buscas, 3, "scan parou a conferencia")
  S.paginas = { { linha(S, 2589, 60, 5) } } S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") igual(S.pediuMeus, 2)
end)
local function ler(S, prof, receitas) S.prof[prof.skillID] = prof S.evento("SKILL_LINES_CHANGED") S.janela, S.receitas = prof.skillID, receitas S.evento("TRADE_SKILL_SHOW") S.passar(2) end
local function rec(nome, cor, fim, qtd, faz, rende) local m = {} for id in pairs(qtd) do m[#m + 1] = id end return { name = nome, learned = true, relativeDifficulty = cor, maxTrivialLevel = fim, numSkillUps = 1, mats = m, qtd = qtd, faz = faz, rende = rende } end
local ALF = { skillID = 197, name = "Alfaiataria", rank = 50, maxRank = 60 }
local PS = { skillID = 129, name = "Primeiros Socorros", rank = 70, maxRank = 75 }
T("reserva: conta pela cor, para no limite e soma as profissoes", function()
  local S, ns = novo() local P = ns.Profissoes
  ler(S, ALF, { rec("Camisa", 0, 200, { [2589] = 2 }), rec("Capa", 1, 200, { [2589] = 1 }) }) local n, p = P.Precisa(2589)
  igual(n, 14, "amarela: 10 pontos / 0,75") igual(p[1].receita, "Capa") igual(p[1].ate, 60)
  ler(S, PS, { rec("Atadura", 2, 200, { [2589] = 1 }) }) n, p = P.Precisa(2589) igual(n, 34, "14 + 5/0,25") igual(p[1].nome, "Primeiros Socorros") igual(p[2].nome, "Alfaiataria")
  igual(P.Precisa(2447), nil) S.receitas = { rec("Sem fim", 1, 0, { [2447] = 3 }) } S.evento("TRADE_SKILL_LIST_UPDATE") S.passar(2) igual(P.Precisa(2447), 20, "sem saber quando fica cinza, a chance nao cai")
end)
T("reserva: a cor vai caindo ate a receita ficar cinza", function()
  local S, ns = novo() ler(S, ALF, { rec("Camisa", 0, 56, { [2589] = 3 }) }) local n, p = ns.Profissoes.Precisa(2589)
  igual(n, math.ceil(3 * (2 + 2 / 0.75 + 2 / 0.25) - 0.001)) igual(p[1].ate, 56)
  S.prof[197] = { skillID = 197, name = "Alfaiataria", rank = 54, maxRank = 60 } S.evento("SKILL_LINES_CHANGED") igual(ns.Profissoes.Precisa(2589), 24, "subiu: refaz a conta sem reler")
  S.prof[197].rank = 56 S.evento("SKILL_LINES_CHANGED") igual(ns.Profissoes.Precisa(2589), nil)
end)
T("reserva: abre o material que voce mesmo faz, sem laco infinito", function()
  local S, ns = novo() ler(S, ALF, { rec("Peça", 3, 40, { [2589] = 2 }, 2447), rec("Camisa", 0, 200, { [2447] = 3 }), rec("Desfaz", 3, 40, { [2447] = 1 }, 2589) })
  igual(ns.Profissoes.Precisa(2447), 30) igual(ns.Profissoes.Precisa(2589), 60) igual(ns.Profissoes.Uso(2589, ns.InfoItem(2589)).estado, "agora")
end)
T("reserva: no limite avisa do treinador; sem receita que de ponto nao inventa", function()
  local S, ns = novo() ler(S, { skillID = 197, name = "Alfaiataria", rank = 75, maxRank = 75 }, { rec("Camisa", 0, 200, { [2589] = 1 }) })
  local n, p = ns.Profissoes.Precisa(2589) igual(n, 25) tem(ns.Profissoes.Frase(p), "exige o treinador") tem(S.falas[#S.falas], "limite de 75")
  S.receitas = { rec("Camisa", 3, 60, { [2589] = 1 }) } S.evento("TRADE_SKILL_LIST_UPDATE") S.passar(2) igual(ns.Profissoes.Precisa(2589), nil) igual(ns.Profissoes.Uso(2589, ns.InfoItem(2589)).estado, "cinza")
end)
T("reserva: veredito explica, sobra vai para o leilao e numero fixo vence", function()
  local S, ns = novo() abrir(S) escanear(S) S.bolsa[1] = { id = 2589, n = 55 } S.prof[197] = ALF S.evento("SKILL_LINES_CHANGED")
  local function v(n) return ns.Veredito.Avaliar(2589, ns.InfoItem(2589), false, n) end
  tem(v(55).motivo, "Separo 40 por garantia") igual(v(55).anunciar, 15)
  ler(S, ALF, { rec("Camisa", 0, 200, { [2589] = 1 }) }) igual(v(55).anunciar, 45) tem(v(55).motivo, "Guarde 10: subir Alfaiataria de 50 a 60 pede cerca de 10, fazendo Camisa. Anuncie o resto: 45.")
  igual(v(4).codigo, "guardar") tem(v(4).motivo, "Faltam cerca de 6") tem(v(11).motivo, "Sobram 1, mas")
  S.G.SlashCmdList.PAYDAY("reserva 20") igual(v(55).anunciar, 35) tem(v(55).motivo, "reserva fixa") S.G.SlashCmdList.PAYDAY("reserva auto") igual(v(55).anunciar, 45)
end)
T("reserva: ao abrir a janela diz a receita mais barata, uma vez por nivel", function()
  local S, ns = novo() abrir(S) escanear(S) ler(S, ALF, { rec("Cara", 0, 200, { [900] = 1 }), rec("Barata", 0, 200, { [2589] = 2 }), rec("Sem preco", 0, 200, { [2770] = 1 }) })
  local f = S.falas[#S.falas] tem(f, "Alfaiataria de 50 a 60: faça cerca de 10x Barata. Material: 20 Tecido de Linho (uns") local n = #S.falas
  S.evento("TRADE_SKILL_LIST_UPDATE") S.passar(2) igual(#S.falas, n)
end)
T("reserva: leitura antiga, sem quantidades, pede para abrir de novo", function()
  local S, ns = novo() S.prof[197] = ALF S.evento("SKILL_LINES_CHANGED") ns.char.receitas[197] = { quando = 1, rank = 50, mats = { [2589] = "agora" } }
  igual(ns.Profissoes.FaltaLer()[1], "Alfaiataria") igual(ns.Profissoes.Reserva(ns.Profissoes.Uso(2589, ns.InfoItem(2589))), 40)
end)
T("card: preco tipico e a metade do que esta a venda, nao o menor", function()
  local _, ns = novo() local t = ns.Anuncios.Tipico igual(t({ { preco = 10, qtd = 1 }, { preco = 70, qtd = 60 }, { preco = 90, qtd = 30 } }), 70) igual(t({ { preco = 10, qtd = 50 }, { preco = 70, qtd = 50 } }), 10)
end)
T("card: anuncio com os dois valores lado a lado e o custo de retirar", function()
  local S, ns = novo() meus(S, ns) local c = ns.Anuncios.Cartao(ns.Anuncios.lista[1]) local v = {} for _, q in ipairs(c.quadros) do v[q[1]] = q[2] end
  igual(#c.quadros, 8) igual(c.selo, "VALE RETIRAR") igual(v["Mais baratas que a sua"], 50) igual(v["Se vender como está"], ns.Dinheiro(1900)) igual(v["Anunciando a " .. ns.Dinheiro(59)], ns.Dinheiro(56 * 20)) igual(v["Depósito que perde"], "não sei")
  igual(v["Preço típico agora"], ns.Dinheiro(60)) tem(S.tela(), "Seu preço, cada\n" .. ns.Dinheiro(100))
end)
T("card: trocar de aba nao deixa numeros da anterior", function()
  local S, ns = novo() meus(S, ns) S.G.SlashCmdList.PAYDAY("vendidos") S.passar(0.1) assert(not S.tela():find("Seu preço, cada", 1, true))
end)
local function nova(nome, fim, qtd, faz) local x = rec(nome, 0, fim, qtd, faz) x.learned = false return x end
local function treinar(S, lista) S.treinador = lista S.evento("TRAINER_SHOW") S.passar(1) end
local function couro(rank, max, receitas) local S, ns = novo() abrir(S) escanear(S)
  ler(S, { skillID = 197, name = "Alfaiataria", rank = rank, maxRank = max }, receitas) return S, ns, function(n) return ns.Veredito.Avaliar(2589, ns.InfoItem(2589), false, n) end end
T("receita futura: sem treinador diz a receita e manda visitar", function()
  local S, ns, v = couro(60, 75, { nova("Manto", 200, { [2589] = 2 }) }) local r = v(55)
  igual(r.codigo, "anunciar") igual(r.anunciar, 55) tem(r.motivo, "Alfaiataria usa em Manto, que você ainda não tem. Fale com o treinador de Alfaiataria")
  treinar(S, { { "Outra", "Alfaiataria", 80 } }) tem(v(55).motivo, "não mostra em que ponto") tem(S.falas[#S.falas], "1 receitas de Alfaiataria")
end)
T("receita futura: longe vende, perto guarda, passou aprende", function()
  local S, ns, v = couro(60, 75, { nova("Manto", 200, { [2589] = 1 }) }) treinar(S, { { "Manto", "Alfaiataria", 100 } }) local r = v(55)
  igual(r.codigo, "anunciar") igual(r.anunciar, 55) tem(r.motivo, "Manto abre no ponto 100 de Alfaiataria, e você está no 60: faltam 40. Está longe")
  local function sobe(n, max) S.prof[197].rank, S.prof[197].maxRank = n, max S.evento("SKILL_LINES_CHANGED") end
  sobe(84, 150) tem(v(55).motivo, "faltam 16. Está longe") sobe(85, 150) r = v(55) tem(r.motivo, "faltam 15. Está perto: guarde cerca de 25 e anuncie o resto: 30.") igual(r.anunciar, 30)
  r = v(25) igual(r.codigo, "guardar") igual(r.anunciar, 25) tem(r.motivo, "Se preferir ouro agora") igual(v(1).codigo, "guardar")
  sobe(110, 150) tem(v(55).motivo, "já pode aprender Manto no treinador: pede 100 de Alfaiataria, e você está no 110")
  sobe(200, 225) igual(ns.Profissoes.Uso(2589, ns.InfoItem(2589)).estado, "cinza")
end)
T("receita futura: escolhe a que abre antes, casa pelo item e ignora treinador de classe", function()
  local S, ns, v = couro(60, 75, { nova("Tarde", 200, { [2589] = 1 }), nova("Cedo", 200, { [2589] = 1 }, 900), nova("Sem ponto", 90, { [2589] = 1 }) })
  S.treinadorDeClasse = true treinar(S, { { "Tarde", "Alfaiataria", 61 } }) tem(v(55).motivo, "Fale com o treinador")
  S.treinadorDeClasse = nil treinar(S, { { "Tarde", "Alfaiataria", 120 }, { "Nome diferente", "Alfaiataria", 90, 900 }, { "Sem ponto", "Couraria", 61 } })
  tem(v(55).motivo, "Cedo abre no ponto 90")
end)
T("receita futura: leitura antiga pede para abrir a janela de novo", function()
  local S, ns, v = couro(60, 75, { nova("Manto", 200, { [2589] = 1 }) }) ns.char.receitas[197].novas = nil
  tem(v(55).motivo, "Abra a janela dela de novo") igual(ns.Profissoes.FaltaLer()[1], "Alfaiataria")
end)
-- Preços e estoque sob medida: { item = { preço, à venda } }
local function oficina(precos, receitas) local S, ns = novo() abrir(S) escanear(S) local d = ns.Mercado.Dados() d.preco, d.qtd = {}, {}
  for id, x in pairs(precos) do d.preco[id], d.qtd[id] = x[1], x[2] or 100 end ler(S, ALF, receitas)
  return S, ns, function(nome) for i, r in ipairs(ns.Fabrica.Lista()) do if r.f.nome == nome then return r, i end end end end
T("fazer: lucro sem a taxa, do que mais compensa para o que menos", function()
  local S, ns, v = oficina({ [2589] = { 10 }, [2447] = { 100 }, [903] = { 60 }, [2770] = { 12 }, [904] = { 90000, 1 } }, {
    rec("Bom", 0, 200, { [2589] = 2 }, 2447), rec("Medio", 1, 200, { [2589] = 1 }, 903, 2), rec("Ruim", 3, 60, { [2589] = 5 }, 2770), rec("Solto", 0, 200, { [2589] = 1 }, 904), rec("Encanto", 0, 200, { [2589] = 1 }) })
  local r, i = v("Medio") igual(i, 1) igual(r.venda, 114, "rende 2") igual(r.lucro, 104) r, i = v("Bom") igual(i, 2) igual(r.lucro, 75) igual(r.codigo, "compensa")
  igual(v("Solto").codigo, "incerto") r, i = v("Ruim") igual(r.codigo, "nao") igual(i, 4) igual(v("Encanto"), nil)
end)
T("fazer: material pelo caminho mais barato, loja, leilao ou voce mesmo", function()
  local S, ns, v = oficina({ [2589] = { 10 }, [2447] = { 500 }, [2770] = { 80 }, [904] = { 2000 } }, { rec("Peça", 0, 200, { [2589] = 2 }, 2770), rec("Capa", 0, 200, { [2770] = 1, [903] = 1 }, 904) })
  igual(v("Capa").codigo, "sem") tem(ns.Fabrica.Cartao(v("Capa")).frase, "Falta o preço de: Água") tem(ns.Fabrica.Cartao(v("Peça")).frase, "a mais que vender só o material")
  S.loja = { { 903, 50, 5 }, { 2589, 1, 1, 3 } } S.evento("MERCHANT_SHOW") local r = v("Capa") igual(r.custo, 30, "peça feita por 20 + agua a 10; estoque limitado nao conta")
  tem(ns.Fabrica.Cartao(r).frase, "vendedor") tem(ns.Fabrica.Cartao(r).frase, "você faz") igual(v("Peça").custo, 20)
end)
T("fazer: receitas em circulo nao travam", function()
  local S, ns, v = oficina({ [2447] = { 100 } }, { rec("Ida", 0, 200, { [2589] = 1 }, 2770), rec("Volta", 0, 200, { [2770] = 1 }, 2589) }) igual(v("Ida").codigo, "sem")
end)
T("fazer: poucos a venda e preco incerto, mesmo com lucro normal", function()
  local S, ns, v = oficina({ [2589] = { 10 }, [2447] = { 50, 2 }, [903] = { 50, 3 }, [2770] = { 500, 9 }, [904] = { 500, 10 } }, { rec("Dois", 0, 200, { [2589] = 1 }, 2447), rec("Tres", 0, 200, { [2589] = 1 }, 903), rec("Caro", 0, 200, { [2589] = 1 }, 2770), rec("Farto", 0, 200, { [2589] = 1 }, 904) })
  igual(v("Dois").codigo, "incerto") igual(v("Tres").codigo, "compensa") igual(v("Caro").codigo, "incerto") igual(v("Farto").codigo, "compensa")
end)
T("fazer: comprar perde, mas quem ja tem o material ganha", function()
  local S, ns, v = oficina({ [2589] = { 100 }, [2447] = { 102 } }, { rec("Quase", 2, 200, { [2589] = 1 }, 2447) }) S.bolsa[1] = { id = 2589, n = 7 }
  local r = v("Quase") igual(r.lucro, -4) igual(r.codigo, "tendo") igual(r.agora, 7) tem(ns.Fabrica.Cartao(r).frase, "Se você já tem, fazer rende " .. ns.Dinheiro(1))
end)
T("fazer: a aba mostra a conta longe do leilao e A nao faz nada", function()
  local S, ns = oficina({ [2589] = { 10 }, [2447] = { 100 } }, { rec("Bom", 0, 200, { [2589] = 2 }, 2447) }) S.evento("AUCTION_HOUSE_CLOSED") S.passar(1)
  S.G.SlashCmdList.PAYDAY("fazer") S.passar(0.1) igual(ns.Painel.Modo(), "fazer") tem(S.tela(), "itens que você pode criar") tem(S.tela(), "COMPENSA") tem(S.tela(), "Lucro por vez\n" .. ns.Dinheiro(75)) tem(S.tela(), "Dá ponto\nSim")
  S.prof[185] = { skillID = 185, name = "Culinária", rank = 10, maxRank = 75 } S.evento("SKILL_LINES_CHANGED") ns.Painel.Recarregar() tem(S.tela(), "abra a janela de: Culinária")
  S.apertar("PAD1") igual(#S.posts, 0) tem(S.tela(), "abra a janela da profissão") S.G.SlashCmdList.PAYDAY("fazer") igual(ns.Painel.Modo(), "inicio")
end)
T("fazer: sem receitas ou sem precos, explica o que falta", function()
  local S, ns = novo() S.G.SlashCmdList.PAYDAY("fazer") tem(S.tela(), "Abra uma vez a janela de cada profissão") ler(S, ALF, { rec("Bom", 0, 200, { [2589] = 2 }, 2447) }) ns.Painel.Recarregar() tem(S.tela(), "Escaneie o leilão")
end)
T("moedas: usa os desenhos do jogo e, sem eles, as letras", function()
  local S, ns = novo() tem(ns.Dinheiro(10203), "1|cffffd700o|r 2|cffc7c7cfp|r 3|cffeda55fc|r")
  S.G.GOLD_AMOUNT_TEXTURE, S.G.SILVER_AMOUNT_TEXTURE, S.G.COPPER_AMOUNT_TEXTURE = "%d|Touro:%d:%d|t", "%d|Tprata:%d:%d|t", "%d|Tcobre:%d:%d|t"
  igual(ns.Dinheiro(10203), "1|Touro:0:0|t 2|Tprata:0:0|t 3|Tcobre:0:0|t") igual(ns.Dinheiro(0), "0|Tcobre:0:0|t") igual(ns.Dinheiro(500), "5|Tprata:0:0|t")
  S.bolsa[1] = { id = 900, n = 1 } abrir(S) escanear(S) for _, m in ipairs { "anuncios", "giro", "fazer", "ofertas", "achados", "vender" } do ns.Painel.IrPara(m) S.passar(0.5) end tem(S.tela(), "|Tprata")
end)
local function posicao(S, nome) return S.tela():find(nome, 1, true) end
T("vender: o que nao compensa aparece depois, com o motivo; missao nao aparece", function()
  local S, ns = novo() S.bolsa[1] = { id = 2589, n = 1 } S.bolsa[2] = { id = 900, n = 1 } S.bolsa[3] = { id = 902, n = 1 } S.bolsa[4] = { id = 5175, n = 1 } S.bolsa[5] = { id = 903, n = 1, preso = true } abrir(S) escanear(S)
  assert(posicao(S, "Machado") < posicao(S, "Linho")) igual(posicao(S, "Totem"), nil, "ferramenta fora") igual(posicao(S, "Carta"), nil) igual(posicao(S, "Água"), nil)
  S.apertar("PADDDOWN") S.passar(0.5) tem(S.tela(), "renderia só " .. ns.Dinheiro(57 - 13) .. " a mais")
end)
T("vender: preco salvo basta depois de recarregar, e a consulta atualiza ele", function()
  local S, ns = novo() pronto(S) S.apertar("PADDDOWN") S.passar(0.5) S.faixas[2589] = { { 90, 10 }, { 95, 10 } } S.mandou = nil S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  igual(ns.Mercado.Preco(2589), 90) igual(S.mandou, nil) S.faixas[900] = { { 9999, 1 } } S.apertar("PADDUP") S.passar(0.5) S.evento("ITEM_SEARCH_RESULTS_UPDATED", S.chave(900), nil) igual(ns.Mercado.Preco(900), 2500, "versoes diferentes nao misturam")
end)
T("vender: sem nenhuma referencia de preco, nao anuncia por 1 cobre", function()
  local S, ns = novo() S.itens[905] = { "Novidade", 1, 0, 7, 5, true } S.bolsa[1] = { id = 905, n = 3 } S.faixas[905] = {} abrir(S) S.passar(0.5) S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 905)
  S.apertar("PAD1") tem(S.tela(), "nenhum preço de referência") S.passar(0.5) S.apertar("PAD1") igual(#S.posts, 0)
end)
T("comprar: usa o scan salvo por 2 horas em vez de escanear", function()
  local function tenta(idade) local S, ns = novo() abrir(S) escanear(S) S.evento("AUCTION_HOUSE_CLOSED") S.passar(1) ns.Ofertas.quando = nil local d = ns.Mercado.Dados() d.quando = S.G.time() - idade ns.Ofertas.Fechou()
    abrir(S) S.mandou = nil ns.Painel.IrPara("ofertas") local m = S.mandou S.passar(1) return m, #d.hist[2589], S, ns end
  local m, n = tenta(3600) igual(m, nil) igual(n, 1, "nao conta duas vezes no historico") igual((tenta(7201)), "browse")
  local _, _, S = tenta(60) S.passar(200) S.mandou = nil S.apertar("PAD3") igual(S.mandou, "browse", "X escaneia sempre")
end)
T("compras: a da aba Comprar fica salva e o card mostra lucro ou prejuizo", function()
  local S, ns = novo() ofertas(S, ns) ir(S, ns, "comprar", 2589) S.apertar("PAD1") S.evento("COMMODITY_PRICE_UPDATED", 20, 800) S.passar(1) S.apertar("PAD1") igual(ns.Compras.Ultima(2589), nil, "so depois de confirmada")
  S.evento("COMMODITY_PURCHASE_SUCCEEDED") igual(ns.Compras.Ultima(2589), 20) igual(ns.Compras.Resultado(2589, 60), 37) igual(ns.Compras.Resultado(2589, 10), -11)
  S.bolsa = { { id = 2589, n = 40 } } ns.Painel.IrPara("vender") S.passar(0.5) S.faixas[2589] = { { 11, 500 } } S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 2589) tem(S.tela(), "Última compra, cada\n" .. ns.Dinheiro(20)) tem(S.tela(), "Prejuízo, cada\n" .. ns.Dinheiro(11))
  S.apertar("PAD1") tem(S.tela(), "Vai dar prejuízo")
end)
T("compras: le a nota do correio e fica com a mais recente", function()
  local S, ns = novo() local U = ns.Compras.Ultima
  S.correio = { { "Tecido de Linho", 1000, 20, 29, 0, 0, 0, tipo = "buyer", id = 2589 }, { "Tecido de Linho", 600, 20, 25, 0, 0, 0, tipo = "buyer", id = 2589 }, { "Anel", 5000, 1, 29, 0, 0, 0, id = 904 } } S.evento("MAIL_INBOX_UPDATE")
  igual(U(2589), 50) igual(select(2, U(2589)), S.G.time() - 86400) igual(U(904), nil, "venda nao e compra") ns.Compras.Registrar(2589, 10, 100, S.G.time()) S.evento("MAIL_INBOX_UPDATE") igual(U(2589), 10)
  tem(ns.Compras.Frase(2589, 100), "lucro de " .. ns.Dinheiro(55))
end)
local function banco(S, itens, conta)
  S.bancos[0][6] = itens S.bancos[2][15] = conta S.temConta = conta ~= nil S.bancoVisivel = true S.evento("BANKFRAME_OPENED")
end
local function sai(S) S.evento("BANKFRAME_CLOSED") S.bancoVisivel = false S.evento("BAG_UPDATE_DELAYED") S.passar(1) end
T("banco: guarda ao abrir, vale de longe e diz de quando e", function()
  local S, ns = novo() local Q = ns.Banco.Quantos igual(Q(2589), 0) igual(ns.Banco.Quando(), nil) banco(S, { { id = 2589, n = 20 }, { id = 2589, n = 15 }, { id = 901, n = 1 } })
  igual(Q(2589), 35) S.bancos[0][6][2] = nil S.evento("BAG_UPDATE_DELAYED") igual(Q(2589), 20, "tirou 15") sai(S) igual(Q(2589), 20, "fechar nao apaga")
  S.bolsa[1] = { id = 2589, n = 5 } S.passar(2 * 3600) S.dica(S.G.GameTooltip, { id = 2589 }) local t = table.concat(S.G.GameTooltip.linhas, "\n") tem(t, "bolsa 5, banco 20") tem(t, "Banco visto há 2 h")
  S.bancoVisivel = false S.evento("BANKFRAME_OPENED") igual(Q(2589), 20, "sem poder ler, fica a leitura anterior")
  S.bancoVisivel = true S.semEspacos = true S.evento("BANKFRAME_OPENED") S.passar(1) igual(Q(2589), 20, "os espacos ainda nao chegaram") S.semEspacos = nil
  S.evento("BANKFRAME_CLOSED") S.bancos[0][6] = {} S.evento("BAG_UPDATE_DELAYED") igual(Q(2589), 20, "fechado nao le")
end)
T("banco: esvaziar o banco zera; o da conta soma e fica em outro lugar", function()
  local S, ns = novo() banco(S, { { id = 2589, n = 20 } }, { { id = 2589, n = 7 } }) igual(ns.Banco.Quantos(2589), 27) igual(ns.char.banco.itens[1].qtd, 20) igual(ns.db.bancoConta.itens[1].qtd, 7)
  S.bancos[0][6] = {} S.evento("BAG_UPDATE_DELAYED") igual(ns.Banco.Quantos(2589), 7)
end)
T("banco: na Bolsa fica no fim da lista, como consulta", function()
  local S, ns = novo() S.bolsa[1] = { id = 2447, n = 3 } local P = ns.Painel P.IrPara("vender") tem(S.tela(), "Abra o banco uma vez") banco(S, { { id = 2589, n = 20 }, { id = 2447, n = 4 } })
  igual(P.linhas[1].item.itemID, 2447) igual(P.linhas[1].item.banco, nil) assert(P.linhas[2].item.banco and P.linhas[3].item.banco) igual(P.linhas[2].rotulo.texto, "FALTA ESCANEAR") tem(P.linhas[2].nome.texto, "(no banco)") assert(not P.linhas[1].nome.texto:find("banco", 1, true)) tem(S.tela(), "No fim, o banco.") tem(S.tela(), "Na bolsa\n3") tem(S.tela(), "No banco\n4")
  P.Mover(1) tem(S.tela(), "Está no banco: para usar") tem(S.tela(), "Banco visto agora há pouco.")
end)
T("banco: no leilao nao pode ser anunciado nem gasta consulta", function()
  local S, ns = novo() banco(S, { { id = 2447, n = 9 }, { id = 2589, n = 20 } }) sai(S) pronto(S) local P = ns.Painel local function vai(id) for i, l in ipairs(P.linhas) do if l.item and l.item.banco and l.item.itemID == id then l.scripts.OnClick(l) return i end end error("sem linha") end
  igual(vai(2589), 4, "depois dos 3 da bolsa") igual(vai(2447), 5) S.passar(1) local n = #S.buscas for _ = 1, 4 do S.apertar("PAD1") S.passar(1) end igual(#S.posts, 0) tem(S.tela(), "Retire de lá para anunciar") for _, id in ipairs(S.buscas) do assert(id ~= 2447, "consultou o do banco") end
  S.apertar("PADRSHOULDER") S.apertar("PADDRIGHT") S.apertar("PAD4") igual(#S.posts, 0) S.apertar("PADDUP") S.apertar("PADDUP") S.passar(0.5)
  for i, l in ipairs(P.linhas) do if l.item and not l.item.banco and l.item.itemID == 2589 then l.scripts.OnClick(l) end end S.passar(0.5) S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 2589) tem(S.tela(), "No banco há mais 20") tem(S.tela(), "de 5")
end)
local function naLista(ns) local t = {} for _, l in ipairs(ns.Painel.linhas) do if l.item and l:IsShown() then t[#t + 1] = l.item.itemID .. (l.item.banco and "b" or "") end end table.sort(t) return table.concat(t, " ") end
T("lista: o que ninguem compra e as ferramentas ficam fora, da bolsa e do banco", function()
  local S, ns = novo() local function tudo() return { { id = 5175, n = 1, preso = true }, { id = 7005, n = 1 }, { id = 908, n = 5 }, { id = 906, n = 1, preso = true }, { id = 902, n = 1 }, { id = 907, n = 2 }, { id = 903, n = 1, preso = true }, { id = 2589, n = 5 }, { id = 901, n = 1 } } end
  S.bolsa = tudo() banco(S, tudo()) sai(S) ns.Painel.IrPara("vender")
  igual(naLista(ns), "2589 2589b 903 903b 907 907b", "longe: vinculado que o vendedor compra fica") ns.Painel.Fechar()
  igual(ns.Banco.Quantos(7005), 1, "a dica continua sabendo do banco") abrir(S) escanear(S) S.passar(1) igual(naLista(ns), "2589 2589b 907 907b", "no leilao so o que ele aceita")
end)
T("inicio: e a primeira tela, no leilao e longe dele, com gasto, ganho e lucro", function()
  local S, ns = novo() S.dinheiro = 1000 local P = ns.Painel P.Abrir() igual(P.Modo(), "inicio") tem(S.tela(), "Você gastou\n" .. ns.Dinheiro(0)) S.passar(0.1) S.apertar("PAD1") tem(S.tela(), "Escolha uma aba")
  P.Fechar() P.IrPara("giro") P.Fechar() P.Abrir() igual(P.Modo(), "inicio") P.Fechar() S.evento("AUCTION_HOUSE_SHOW") igual(P.Modo(), "inicio") tem(S.tela(), "Lucro até agora")
  S.correio = { { "Linho", 1000, 20, 29.5, 1010, 60, 50 } } S.evento("MAIL_INBOX_UPDATE") tem(S.tela(), "Você ganhou\n" .. ns.Dinheiro(950)) tem(S.tela(), "1 venda, já")
  ns.Compras.Gastar(2589, "Linho", 5, 2000, S.G.time()) P.Desenhar() tem(S.tela(), "Prejuízo até agora\n" .. ns.Dinheiro(1050)) P.IrPara("giro") igual(P.inicio:IsShown(), false)
end)
T("gasto: a carta da compra feita no Payday nao conta de novo; as outras contam uma vez", function()
  local S, ns = novo() local C, ag = ns.Compras, S.G.time() C.Gastar(2589, "Tecido de Linho", 20, 1000, ag)
  S.correio = { { "Tecido de Linho", 600, 12, 30, 0, 0, 0, tipo = "buyer", id = 2589 }, { "Tecido de Linho", 1000, 20, 30, 0, 0, 0, tipo = "buyer", id = 2589 } }
  S.evento("MAIL_INBOX_UPDATE") igual(C.Gasto(), 1600) S.evento("MAIL_INBOX_UPDATE") igual(C.Gasto(), 1600, "a caixa atualizou") igual(select(2, C.Gasto()), 2)
  C.Gastar(903, "Água", 10, 300, ag) S.correio = { { "Água", 120, 4, 30, 0, 0, 0, tipo = "buyer", id = 903 }, { "Água", 180, 6, 30, 0, 0, 0, tipo = "buyer", id = 903 } } S.evento("MAIL_INBOX_UPDATE") igual(C.Gasto(), 1900, "veio em duas cartas")
end)
T("gasto: o que ja estava salvo entra, e a carta dele que ficou no correio nao soma", function()
  local S, ns = novo() ns.char.gasto = nil ns.char.compras = { [2589] = { qtd = 5, total = 500, quando = S.G.time() - 86400 } } igual(ns.Compras.Gasto(), 500)
  S.correio = { { "Tecido de Linho", 500, 5, 29, 0, 0, 0, tipo = "buyer", id = 2589 } } S.evento("MAIL_INBOX_UPDATE") igual(ns.Compras.Gasto(), 500)
end)
T("gasto: comprar em Oportunidades soma na hora", function() for _, primeira in ipairs { true, false } do
  local S, ns = novo() ofertas(S, ns) local o = ir(S, ns, "comprar", 2589) local custo = o.custo S.apertar("PAD1") S.evento("COMMODITY_PRICE_UPDATED", 1, custo) S.passar(1) S.apertar("PAD1") if primeira then ns.char.gasto = nil else ns.Compras.Gasto() end S.evento("COMMODITY_PURCHASE_SUCCEEDED") igual(ns.Compras.Gasto(), custo, "a primeira de todas nao conta em dobro") end
end)
T("dica: o que sumiu em 24 h, em numeros crus, ou dados insuficientes", function()
  local S, ns = novo() local tt = S.G.GameTooltip local function dica(id) tt.linhas = {} S.dica(tt, { id = id }) return table.concat(tt.linhas, "\n") end
  assert(not dica(2589):find("Sumiram", 1, true), "sem preco nao fala") abrir(S) scan(S, { { 2589, 50, 20000 }, { 903, 5, 9 } }) tem(dica(2589), "Sumiram em 24 h: dados insuficientes")
  S.salto = 2 * 3600 scan(S, { { 2589, 50, 12000 }, { 903, 5, 9 } }) tem(dica(2589), "dados insuficientes") S.salto = 4 * 3600 scan(S, { { 2589, 50, 5000 }, { 903, 5, 9 } })
  tem(dica(2589), "Sumiram em 24 h: 15.000") tem(dica(2589), "Em 4 h medidas entre scans") tem(dica(903), "Sumiram em 24 h: 0") assert(not dica(2589):find("provável venda", 1, true))
  S.salto = 25 * 3600 igual(ns.Vendas.Sumiu(2589), nil, "o primeiro bloco ja passou das 24 h") igual(#ns.Mercado.Dados().blocos, 2)
end)
local function an(p, q, seg, x) local a = { preco = p, qtd = q, vezes = 1, segundos = seg } for k, v in pairs(x or {}) do a[k] = v end return a end
T("tempo: sumiu antes da hora e provavel venda; depois da hora pode ter vencido", function()
  local S, ns = novo() local H = ns.Tempo H.Conferi(2589, { an(10, 100, 7200), an(20, 50, 90000), an(30, 40, 90000, { meu = true }), an(40, 5, 90000) }, true, false, true) igual(H.Divisao(2589), nil)
  S.salto = 3 * 3600 H.Conferi(2589, { an(20, 30, 80000), an(40, 9, 80000) }, true, false, true) local a, b, h = H.Divisao(2589) igual(a, 20) igual(b, 100) igual(h, 3)
  ns.Mercado.Dados().preco[2589] = 9 S.dica(S.G.GameTooltip, { id = 2589 }) tem(table.concat(S.G.GameTooltip.linhas, "\n"), "20 sumiram com tempo sobrando, provável venda; 100 podem ter vencido")
  H.Comprei(2589) S.salto = 4 * 3600 H.Conferi(2589, {}, true, false, true) igual(H.Divisao(2589), 20, "o que eu comprei nao conta") S.salto = 30 * 3600 igual(H.Divisao(2589), nil, "passou das 24 h")
end)
T("tempo: sem o tempo de todos, nao divide; pagina incompleta nao vira sumico", function()
  local S, ns = novo() local H = ns.Tempo H.Conferi(2589, { an(10, 100, 90000), an(20, 50) }, true, false, true) S.salto = 7200 H.Conferi(2589, {}, true, false, true) igual(H.Divisao(2589), nil)
  H.Conferi(903, { an(10, 100, 90000), an(20, 50, 90000), an(30, 50, 90000) }, true, false, true) S.salto = 2 * 7200 H.Conferi(903, { an(10, 90, 90000), an(20, 10, 90000) }, true, false, false) igual(H.Divisao(903), 10, "a partir de 20 nao sei")
end)
T("tempo: o teste conta o que veio preenchido na conferencia", function()
  local S, ns = novo() local function fala() local n = #S.falas S.G.SlashCmdList.PAYDAY("tempo") return table.concat(S.falas, "\n", n + 1) end tem(fala(), "ainda não testei") ofertas(S, ns) tem(fala(), "Veio vazio") assert(ns.db.tempo.material.linhas > 0)
  ns.Tempo.Recomecar() ns.Tempo.Conferi(2589, { an(10, 5, 1200), an(20, 5, 7200) }, true, false, true) tem(fala(), "material: 2 anúncios de 1 itens; tempo exato em 2, faixa de tempo em 0, de 20 min a 2 h") tem(fala(), "Veio completo") tem(fala(), "avulsos: nenhum anúncio lido")
  ns.Tempo.Conferi(2589, { an(10, 5) }, true, false, true) tem(fala(), "Veio só em parte")
end)
T("oportunidades: a saida estimada aparece na lista", function()
  local S, ns = novo() ofertas(S, ns) local o = ir(S, ns, "comprar", 2589) igual(ns.Ofertas.Valores(o)[6], "não sei") local d = ns.Mercado.Dados() d.saida = { [2589] = { 15366, 3 } } d.saidaHoras = 24 ns.Painel.Desenhar() tem(S.tela(), "~15.366/dia")
end)
T("anunciados: conta as vezes que o item foi anunciado, sem repetir o mesmo anuncio", function()
  local S, ns = novo() local A = ns.Anuncios abrir(S) S.meus = { { 1, 2589, 5, 500, 9000 }, { 2, 2589, 5, 500, 9000 } } S.evento("OWNED_AUCTIONS_UPDATED") igual(A.Vezes(2589), 1, "em seguida") S.salto = 7200 S.evento("OWNED_AUCTIONS_UPDATED") igual(A.Vezes(2589), 1, "o mesmo anuncio")
  S.meus = { { 3, 2589, 5, 500, 9000 } } S.evento("OWNED_AUCTIONS_UPDATED") igual(A.Vezes(2589), 2) S.meus = { { 1, 2589, 5, 500, 9000 }, { 3, 2589, 5, 500, 9000 } } S.salto = 9000 S.evento("OWNED_AUCTIONS_UPDATED") igual(A.Vezes(2589), 2, "voltou para a lista")
  S.salto = 20000 A.Anunciei(4, { itemID = 2589, qtd = 1, preco = 9, duracao = 1 }) ns.Painel.IrPara("anuncios") tem(S.tela(), "3ª vez anunciado.") S.bolsa[1] = { id = 2589, n = 3 } ns.Painel.IrPara("vender") tem(S.tela(), "Já foi anunciado 3 vezes.") igual(A.Vezes(903), 0)
end)
T("banco: mostra o veredito de verdade, e a bolsa cobre a reserva antes", function()
  local S, ns = novo() abrir(S) escanear(S) S.evento("AUCTION_HOUSE_CLOSED") banco(S, { { id = 2589, n = 20 }, { id = 900, n = 1 } }) local function v(id) for _, g in ipairs(ns.Banco.Lista()) do if g.itemID == id then return g.veredito end end end
  igual(v(2589).codigo, "anunciar") igual(v(900).codigo, "anunciar") ns.Painel.IrPara("vender") igual(ns.Painel.linhas[1].rotulo.texto, "ANUNCIAR")
  S.prof[197] = { skillID = 197, name = "Alfaiataria", rank = 50, maxRank = 75 } ns.Profissoes.Reserva = function(u) return u and 30 or 0 end local U = ns.Profissoes.Uso ns.Profissoes.Uso = function(id) if id == 2589 then return { estado = "agora", nome = "Alfaiataria" } end end
  igual(v(2589).codigo, "guardar") S.bolsa[1] = { id = 2589, n = 30 } igual(v(2589).codigo, "anunciar") igual(v(2589).anunciar, 20) tem(v(2589).motivo, "já tem fora daqui") S.bolsa[1].n = 20 igual(v(2589).anunciar, 10) ns.Profissoes.Uso = U
end)
T("pago: media das compras, e a venda tira a mais velha", function()
  local S, ns = novo() local C, ag = ns.Compras, S.G.time() C.Gastar(2589, "Tecido de Linho", 10, 1000, ag) igual(C.Media(2589), 100) C.Gastar(2589, "Tecido de Linho", 30, 1200, ag) igual(C.Media(2589), 55) igual(select(2, C.Media(2589)), 2)
  S.correio = { { "Tecido de Linho", 1000, 10, 30, 0, 0, 0, tipo = "buyer", id = 2589 }, { "Tecido de Linho", 600, 15, 29, 570, 0, 30 } } S.evento("MAIL_INBOX_UPDATE") S.evento("MAIL_INBOX_UPDATE")
  igual(C.Media(2589), 40, "a carta da compra nao conta de novo; sairam os 10 mais velhos e 5 dos outros") igual(ns.char.lotes[2589][1].qtd, 25)
  S.salto = 7200 S.correio = { { "Tecido de Linho", 500, 5, 30, 0, 0, 0, tipo = "buyer", id = 2589 } } S.evento("MAIL_INBOX_UPDATE") igual(C.Media(2589), 50, "compra fora do Payday entra pela carta") igual(C.Media(903), nil)
  C.Vendi("Tecido de Linho", 99) igual(C.Media(2589), nil, "vendeu tudo")
end)
T("pago: a compra salva antes vira o primeiro lote, sem o que ja vendeu", function()
  local S, ns = novo() local ag = S.G.time() ns.char.compras = { [2589] = { qtd = 10, total = 1000, quando = ag - 900 }, [903] = { qtd = 4, total = 400, quando = ag - 900 }, [2447] = { qtd = 4, total = 80, quando = ag } }
  ns.char.vendas.itens = { ["Tecido de Linho"] = { qtd = 4, vezes = 1, recebido = 9, ultima = ag - 10 }, ["Água"] = { qtd = 4, vezes = 1, recebido = 9, ultima = ag - 10 }, ["Botão-da-paz"] = { qtd = 4, vezes = 1, recebido = 9, ultima = ag - 10 } }
  igual(ns.Compras.Media(2589), 100) igual(ns.char.lotes[2589][1].qtd, 6) igual(ns.Compras.Media(903), nil) igual(ns.Compras.Media(2447), 20, "a venda foi antes da compra")
end)
T("pago: a primeira carta lida depois de atualizar nao conta em dobro", function()
  local S, ns = novo() S.correio = { { "Tecido de Linho", 500, 5, 30, 0, 0, 0, tipo = "buyer", id = 2589 } } S.evento("MAIL_INBOX_UPDATE") igual(#ns.char.lotes[2589], 1) igual(ns.char.lotes[2589][1].qtd, 5)
end)
local function decide(ns, x) local d = { classe = 7, vendedor = 10, total = 20, leilao = 100, nivel = 1, reserva = 0, temScan = true } for k, v in pairs(x) do d[k] = v end return ns.Veredito.Decidir(d) end
T("pago: vender no prejuizo vira ESPERAR, com o minimo que nao perde", function()
  local S, ns = novo() local r = decide(ns, { pago = 120 }) igual(r.codigo, "esperar") tem(r.motivo, "prejuízo de " .. ns.Dinheiro(25) .. " cada") tem(r.motivo, "a partir de " .. ns.Dinheiro(127))
  igual(ns.Compras.Minimo(120), 127) assert(math.floor(126 * 0.95) < 120) igual(decide(ns, { pago = 95 }).codigo, "anunciar") igual(decide(ns, {}).codigo, "anunciar", "coletado segue como antes") igual(decide(ns, { pago = 120, leilao = false }).codigo, "esperar")
  igual(decide(ns, { pago = 120, leilao = false, temScan = false }).codigo, "scan") igual(decide(ns, { pago = 120, vinculado = true }).codigo, "vender") igual(decide(ns, { pago = 120, classe = 12 }).codigo, "guardar") igual(decide(ns, { pago = 120, vendedor = 130 }).codigo, "vender", "o vendedor paga mais")
  r = decide(ns, { pago = 92, vendedor = 90 }) igual(r.codigo, "anunciar") tem(r.motivo, "no vendedor dá prejuízo") r = decide(ns, { pago = 120, uso = { estado = "agora", nome = "Alquimia" }, reserva = 5 }) igual(r.codigo, "guardar") tem(r.motivo, "a partir de " .. ns.Dinheiro(127))
  local cobre = S.G.C_AuctionHouse.SupportsCopperValues S.G.C_AuctionHouse.SupportsCopperValues = function() return false end igual(ns.Compras.Minimo(120), 200) S.G.C_AuctionHouse.SupportsCopperValues = cobre
end)
T("pago: aparece ESPERAR em Vender, avisa e mesmo assim deixa anunciar", function()
  local S, ns = novo() S.bolsa[1] = { id = 2589, n = 5 } ns.Compras.Registrar(2589, 5, 1000, S.G.time()) abrir(S) escanear(S) S.passar(0.5) S.faixas[2589] = { { 60, 50 } } S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  tem(S.tela(), "ESPERAR") tem(S.tela(), "anuncie a partir de " .. ns.Dinheiro(211)) S.apertar("PAD1") tem(S.tela(), "Vai dar prejuízo.") S.passar(1) S.apertar("PAD1") igual(#S.posts, 1)
end)
T("controle: o card mostra a descricao do item, sem janelinha", function()
  local S, ns = novo() S.descricao = function(id) return { { leftText = "NOME" .. id }, { leftText = "Peito", rightText = "|cffff0000Couro|r" }, { leftText = " " }, { leftText = "+3\nForça" }, { leftText = "Preço de venda", type = 11 } } end
  S.bolsa[1] = { id = 2589, n = 5 } ns.Painel.IrPara("vender") tem(S.tela(), "Peito Couro · +3 Força") igual(S.pediuDica, "bolsa") assert(not S.tela():find("NOME2589", 1, true)) assert(not S.tela():find("Preço de venda", 1, true)) igual(S.G.GameTooltip.dono, nil)
  S.controle = false ns.Painel.Desenhar() assert(not S.tela():find("Peito Couro", 1, true), "no mouse ja tem a janelinha") S.controle = true
  S.descricao = function() return { { leftText = "x" }, { leftText = ("ação "):rep(90) } } end ns.Painel.Desenhar() tem(S.tela(), "ação...") S.descricao = function() return nil end ns.Painel.Desenhar() ofertas(S, ns) S.descricao = function() return { { leftText = "x" }, { leftText = "Uso: cura" } } end ns.Painel.Desenhar() tem(S.tela(), "Uso: cura") igual(S.pediuDica, "link")
end)
-- guia: itens = { [id] = { venda média, mercado, taxa, vendas por dia } }
local function lote(t) local r = {} for i, x in ipairs(t) do r[i] = { id = i, preco = x[1], qtd = x[2], nome = "a" } end return r end
local function tsm(S, itens, idade) S.G.PaydayGuiaDados = { regiao = "us", quando = S.G.time() - (idade or 0), itens = itens } end
T("guia: vende com frequencia, e o preco e o menor entre venda media e mercado", function()
  local S, ns = novo() local R = ns.Guia.Regra igual(R(1), nil, "sem dados nao sei")
  tsm(S, { { 100, 60, 0.3, 5 }, { 100, 60, 0.29, 50 }, { 100, 60, 0.9, 4.9 }, { 40, 60, 0.5, 19 }, { 40, 0, 0.5, 20 }, { 0, 60, 0.5, 20 } })
  igual(R(1).preco, 60) igual(R(2), false) igual(R(3), false) igual(R(4).preco, 40) igual(R(4, 20), false) igual(R(5, 20).preco, 40) igual(R(6), false) igual(R(99), false, "o TSM nao conhece")
  igual(ns.Guia.Alvo(R(1), { 30, 31, 32 }), 31, "aqui custa menos") igual(ns.Guia.Alvo(R(1), { 30 }, true), 60) igual(ns.Guia.Alvo(R(1), nil), 60)
  S.G.PaydayGuiaDados = { itens = 3 } igual(ns.Guia.Tem(), false, "arquivo estragado")
end)
T("guia: a revenda nao passa do preco de venda, e o que vende pouco nao e aposta", function()
  local _, ns = novo() local A = ns.Ofertas.AvaliarMercadoria local g = { preco = 50, venda = 70, taxa = 0.5, dia = 300 }
  local o = A(lote(M4), ctx { guia = g })[1] igual(o.revenda, 50) igual(o.ganho, 47 * 20 - 200) igual(o.confianca, "boa", "a venda real vale como base")
  igual(#A(lote(M4), ctx { hist = { 90, 100, 110 }, guia = false }), 0) igual(#A(lote(M4), ctx { guia = { preco = 12, venda = 12, taxa = 1, dia = 300 } }), 0, "sem lucro na venda media")
  igual(A(lote { { 10, 20 } }, ctx { guia = g })[1].confianca, "fraca") igual(A(lote { { 1, 200 } }, ctx { guia = g })[1].revenda, 50, "erro de preco grande vale, com venda real")
  o = ns.Ofertas.AvaliarItem(lote { { 100, 1 }, { 1000, 1 }, { 1100, 1 }, { 1200, 1 } }, ctx { guia = { preco = 400, venda = 400, taxa = 0.5, dia = 9 } })[1] igual(o.revenda, 400) igual(o.confianca, "boa")
  igual(#ns.Ofertas.AvaliarItem(lote { { 100, 1 }, { 1000, 1 }, { 1100, 1 }, { 1200, 1 } }, ctx { guia = false }), 0)
  igual(ns.Ofertas.AvaliarItem(lote { { 100, 1 }, { 1000, 1 }, { 1100, 1 }, { 1200, 1 } }, ctx { equipavel = true, varia = true, guia = { preco = 400, venda = 400, taxa = 0.5, dia = 9 } })[1].confianca, "fraca", "bonus misturados")
  igual(A(lote { { 10, 50 }, { 30, 9 } }, ctx { vendedor = 25, guia = false })[1].confianca, "certo", "o vendedor compra sempre")
  igual(A(lote { { 45, 100 }, { 60, 100 } }, ctx { hist = { 60, 60 }, uso = "Alfaiataria", falta = 30, guia = false })[1].confianca, "usar")
end)
T("guia: nao sugere mais que a venda de um dia, mas deixa escolher", function()
  local _, ns = novo() local O = ns.Ofertas local function pilha(dia, daqui) local o = { confianca = "boa", niveis = { { preco = 10, qtd = 5 }, { preco = 60, qtd = 95 } }, max = 100, revenda = 90, guia = { preco = 90, venda = 90, taxa = 0.5, dia = dia }, dia = daqui, resto = 0 } O.Sugerir(o, 100000) return o end
  igual(pilha(200).qtd, 100) local o = pilha(5.9) igual(o.qtd, 5) igual(o.sugerido, 5) igual(pilha(200, 5).qtd, 5, "aqui sai menos") O.Quantidade(o, 1) igual(o.qtd, 10)
  local t = lote { { 10, 20 }, { 20, 30 }, { 100, 5 }, { 101, 5 }, { 102, 5 } } local g = { preco = 99, venda = 99, taxa = 0.5, dia = 300 } igual(#O.AvaliarMercadoria(t, ctx { guia = g }), 2) g.dia = 30 igual(#O.AvaliarMercadoria(t, ctx { guia = g }), 1, "a 2a faixa passa do dia")
  o = { confianca = "boa", niveis = { { preco = 10, qtd = 500 } }, max = 500, revenda = 90, guia = { preco = 90, venda = 90, taxa = 0.5, dia = 9 }, resto = 0 } igual(O.Vale(o, 1e6), false, "os 491 que sobram vendem antes")
end)
T("guia: o scan so confere o que vende, e o card diz a fonte", function()
  local S, ns = novo() tsm(S, { [2589] = { 50, 70, 0.6, 400 }, [2447] = { 500, 500, 0.1, 400 } }) ofertas(S, ns) for _, id in ipairs(S.buscas) do assert(id ~= 2447, "vende pouco") end
  local o = ir(S, ns, "comprar", 2589) igual(o.revenda, 50) tem(S.tela(), "Venda média na região\n" .. ns.Dinheiro(50)) tem(S.tela(), "Vendas por dia na região\n~400") tem(S.tela(), "60% dos anúncios vendem") tem(S.tela(), "Pricing data from TradeSkillMaster") tem(S.tela(), "não do seu servidor") tem(S.tela(), "Itens baratos agora")
  S, ns = novo() tsm(S, { [2589] = { 50, 70, 0.1, 400 } }) ofertas(S, ns) for _, x in ipairs(ns.Ofertas.lista) do assert(x.itemID ~= 2589) end igual(ns.Ofertas.pouco, 1) ns.Ofertas.lista, ns.Ofertas.mensagem = {}, "Nada." tem(ns.Ofertas.Vazio(), "Deixei de fora 1")
end)
T("guia: o que so o TSM acha barato tambem e conferido, sem historico", function()
  local S, ns = novo() S.dinheiro = 20000 tsm(S, { [2447] = { 50, 70, 0.6, 400 } }) S.faixas[2447] = { { 20, 40 }, { 60, 100 }, { 61, 100 }, { 62, 100 } } abrir(S) S.paginas = { { linha(S, 2447, 20, 340) } }
  S.G.SlashCmdList.PAYDAY("oportunidades") S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") S.passar(1) igual(S.buscas[#S.buscas], 2447) S.evento("COMMODITY_SEARCH_RESULTS_UPDATED", 2447) igual(ns.Ofertas.lista[1].qtd, 40) igual(ns.Ofertas.lista[1].revenda, 50)
end)
T("guia: equipamento e estoque de varios dias perdem a vez na conferencia", function()
  local function primeiro(a, b, qa) local S, ns = novo() S.dinheiro = 20000 S.itens[900][3] = 0 S.itens[2447][3] = 0 S.itens[2770][3] = 0 tsm(S, { [a] = { 1000, 1000, 0.6, 10 }, [b] = { 900, 900, 0.6, 10 } }) abrir(S) S.paginas = { { linha(S, a, 100, qa), linha(S, b, 100, 10) } }
    S.G.SlashCmdList.PAYDAY("oportunidades") S.evento("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") S.passar(1) return S.buscas[1] end
  igual(primeiro(2447, 2770, 10), 2447) igual(primeiro(900, 2770, 10), 2770, "equipamento") igual(primeiro(2447, 2770, 31), 2770, "sobra estoque")
end)
T("guia: lista salva de antes dos dados de venda nao volta", function()
  local S, ns = novo() ofertas(S, ns) reabrir(S, ns, 60) S.paginas = {} ns.Painel.IrPara("ofertas") local n = #ns.Ofertas.lista
  S, ns = novo() ofertas(S, ns) reabrir(S, ns, 60) tsm(S, {}) ns.Painel.IrPara("ofertas") igual(#ns.Ofertas.lista, n - 1) for _, o in ipairs(ns.Ofertas.lista) do assert(o.itemID ~= 2589) end
end)
T("guia: Vale ficar de olho, longe do leilao, so com o que cabe no ouro", function()
  local S, ns = novo() S.dinheiro = 20000 tsm(S, { [2589] = { 100, 120, 0.6, 400 }, [2447] = { 100, 100, 0.5, 400 }, [2770] = { 100, 100, 0.5, 19 }, [900] = { 90000, 90000, 0.9, 400 }, [901] = { 100, 100, 0.9, 400 }, [7777] = { 100, 100, 0.9, 400 } })
  ns.Painel.IrPara("guia") S.passar(0.1) local function ids() local t = {} for _, x in ipairs(ns.Guia.Lista()) do t[#t + 1] = x.itemID end return table.concat(t, " ") end
  igual(ids(), "2589 2447") tem(S.tela(), "FALTA ESCANEAR") tem(S.tela(), "Pricing data from TradeSkillMaster") local x = ns.Guia.Lista()[1] igual(x.ate, 76) igual(x.qtd, 65) igual(x.lucro, 19 * 65)
  local d = ns.Mercado.Dados() d.quando = S.G.time() d.preco = { [2589] = 76, [2447] = 77 } ns.Painel.Recarregar() tem(S.tela(), "PARECE BARATO") tem(S.tela(), "ESPERE BAIXAR") S.apertar("PADDDOWN") tem(S.tela(), "espere baixar")
  d.hist = { [2589] = { 40 } } igual(ns.Guia.Lista()[2].alvo, 40, "o historico daqui limita") d.preco[2447] = nil igual(ids(), "2589", "nao existe neste leilao")
  ns.db.loja[2589] = 30 igual(ids(), "", "NPC vende") ns.db.opcoes.mostrarNpc = true igual(ids(), "2589") S.apertar("PAD1") tem(S.tela(), "use Oportunidades") S.dinheiro = 303 igual(ids(), "", "passa de 1/4 do ouro")
end)
T("guia: o que esta barato agora sobe, e o que esta longe do preco desce", function()
  local S, ns = novo() S.dinheiro = 20000 tsm(S, { [2589] = { 100, 100, 0.6, 400 }, [2447] = { 100, 100, 0.5, 400 }, [2770] = { 100, 100, 0.4, 400 } })
  local d = ns.Mercado.Dados() d.quando = S.G.time() d.preco = { [2589] = 300, [2447] = 80, [2770] = 76 }
  local t = ns.Guia.Lista() igual(t[1].itemID, 2770, "barato agora") igual(t[2].itemID, 2447) igual(t[3].itemID, 2589)
end)
T("guia: material antes de equipamento, e no maximo 20", function()
  local S, ns = novo() S.dinheiro = 20000 S.itens[900][3] = 0 tsm(S, { [900] = { 100, 100, 0.6, 400 }, [2589] = { 100, 100, 0.5, 400 } }) igual(ns.Guia.Lista()[1].itemID, 2589)
  local t = {} for i = 1, 30 do S.itens[3000 + i] = { "Coisa " .. i, 1, 0, 7, 5, true } t[3000 + i] = { 100, 100, 0.5, 400 } end tsm(S, t) igual(#ns.Guia.Lista(), 20)
end)
T("guia: sem os dados ou com eles velhos, a tela avisa", function()
  local S, ns = novo() ofertas(S, ns) tem(S.tela(), "Sem os dados de venda do TSM") ns.Painel.IrPara("guia") tem(S.tela(), "Atualizar guia") tem(S.tela(), "sem dados de venda")
  tsm(S, { [2589] = { 100, 120, 0.6, 400 } }, 2 * 86400) igual(ns.Guia.Aviso(), nil) tsm(S, { [2589] = { 100, 120, 0.6, 400 } }, 5 * 86400) ns.Painel.Recarregar() tem(S.tela(), "TSM de há 5 dias") tem(S.tela(), "Linho") igual(#ns.Guia.Lista(), 1, "velho avisa, mas vale")
end)
local function avisos(ns) local r = {} for _, i in ipairs(ns.char.retrato.itens) do r[i.nome] = i end return r end
T("retrato: salva a bolsa e o banco com os mesmos vereditos da tela", function()
  local S, ns = novo() abrir(S) escanear(S) S.bolsa[1] = { id = 2589, n = 20 } S.bolsa[2] = { id = 901, n = 1 } S.bolsa[3] = { id = 7005, n = 1 } S.evento("AUCTION_HOUSE_CLOSED") S.evento("BAG_UPDATE_DELAYED")
  igual(ns.char.retrato, nil, "espera juntar") S.passar(6) local r, i = ns.char.retrato, avisos(ns) local v = ns.Veredito.Avaliar(2589, ns.InfoItem(2589), false, 20)
  igual(#r.itens, 1, "lixo cinza e ferramenta fora") igual(i["Tecido de Linho"].codigo, v.codigo) igual(i["Tecido de Linho"].motivo, v.motivo) igual(i["Tecido de Linho"].qtd, 20) igual(i["Tecido de Linho"].leilao, 60) igual(r.ouro, 100000) igual(r.versao, ns.VERSAO) igual(ns.db.nomes[2589], "Tecido de Linho")
  S.bancos[0][6] = { { id = 2447, n = 5 } } S.bancoVisivel = true S.evento("BANKFRAME_OPENED") S.evento("BANKFRAME_CLOSED") S.bancoVisivel = false S.passar(6) assert(avisos(ns)["Botão-da-paz"].banco) igual(avisos(ns)["Tecido de Linho"].banco, nil)
end)
T("retrato: na saida atualiza, mas bolsa vazia nao apaga o anterior", function()
  local S, ns = novo() abrir(S) escanear(S) S.bolsa[1] = { id = 2589, n = 20 } S.evento("PLAYER_ENTERING_WORLD") S.passar(6) S.bolsa[1].n = 7 S.evento("PLAYER_LOGOUT") igual(ns.char.retrato.itens[1].qtd, 7)
  S.bolsa = {} S.evento("PLAYER_LOGOUT") igual(ns.char.retrato.itens[1].qtd, 7, "sem bolsa") S.evento("BAG_UPDATE_DELAYED") S.passar(6) igual(#ns.char.retrato.itens, 0, "jogando, vazia e vazia")
  S.bolsa[1] = { id = 2589, n = 3 } S.combate = true S.evento("BAG_UPDATE_DELAYED") S.passar(6) igual(#ns.char.retrato.itens, 0, "em combate espera") S.combate = false S.evento("BAG_UPDATE_DELAYED") S.passar(6) igual(ns.char.retrato.itens[1].qtd, 3)
  ns.Guia.Lista = function() error("quebrou") end ns.LerBolsa = ns.Guia.Lista S.evento("PLAYER_LOGOUT") igual(ns.char.retrato.itens[1].qtd, 3, "erro na saida nao derruba")
end)
T("retrato: anuncios e lista de olho, sem trocar a lista da tela", function()
  local S, ns = novo() tsm(S, { [2589] = { 100, 120, 0.6, 400 } }) S.meus = { { 1, 2589, 10, 600, 7200 } } abrir(S) ns.Painel.IrPara("anuncios") S.evento("OWNED_AUCTIONS_UPDATED") S.passar(1) local tela = ns.Anuncios.lista
  S.evento("BAG_UPDATE_DELAYED") S.passar(0) ns.Retrato.Tirar() igual(ns.Anuncios.lista, tela, "mesma tabela") local r = ns.char.retrato
  igual(r.anuncios[1].nome, "Tecido de Linho") igual(r.anuncios[1].codigo, tela[1].r.codigo) igual(r.olho[1].itemID, 2589) igual(r.olho[1].ate, 76) assert(r.olhoQuando)
end)
T("venda do que foi comprado guarda o custo, para saber o resultado", function()
  local S, ns = novo() local function carta(...) S.correio = { { ... } } S.evento("MAIL_INBOX_UPDATE") end
  ns.Compras.Gastar(2589, "Tecido de Linho", 10, 1000, S.G.time()) carta("Tecido de Linho", 640, 16, 30, 608, 0, 32)
  local x = ns.char.vendas.itens["Tecido de Linho"] igual(x.comprados, 10) igual(x.custo, 1000) igual(x.recebidoComprados, 380, "so a parte comprada") igual(x.recebido, 608)
  carta("Botão-da-paz", 100, 5, 30, 95, 0, 5) igual(ns.char.vendas.itens["Botão-da-paz"].custo, nil, "achado no chao nao tem custo")
end)
T("todos os comandos rodam", function()
  local S = novo() S.prof[171] = ALQ
  for _, c in ipairs({ "", "ajuda", "status", "profissoes", "item", "proximo", "anterior", "anunciar", "maispreco", "menosqtd", "duracao", "travar", "achados", "ofertas", "oportunidades", "tempo", "vender", "anunciados", "vendidos", "guia", "fazer", "teto 30", "reserva 20", "reserva auto", "reserva", "comparar", "arvore 2", "arvore auto", "aviso", "aviso 10", "aviso desligar", "aviso auto", "auto", "reserva 20", "xyz", "" }) do S.G.SlashCmdList.PAYDAY(c) end
  for _, a in ipairs({ "painel", "escanear", "item", "proximo", "anterior", "anunciar" }) do S.G.PaydayAcao(a) end
end)
return ok .. " passaram, " .. #falhas .. " falharam\n" .. table.concat(falhas, "\n")

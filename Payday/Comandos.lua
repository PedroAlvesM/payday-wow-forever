-- Comandos e atalhos. Cada ação serve em macro ("/payday escanear") ou em Opções > Atalhos.
local _, ns = ...

local acoes = {}

function acoes.painel() ns.Painel.Alternar() end
function acoes.escanear() ns.Mercado.Escanear() ns.Painel.Desenhar() end
function acoes.proximo() ns.Painel.Mover(1) end
function acoes.anterior() ns.Painel.Mover(-1) end
function acoes.anunciar() ns.Painel.Confirmar() end
function acoes.maispreco() ns.Painel.Preco(1) end
function acoes.menospreco() ns.Painel.Preco(-1) end
function acoes.maisqtd() ns.Painel.Quantidade(1) end
function acoes.menosqtd() ns.Painel.Quantidade(-1) end
function acoes.duracao() ns.Painel.Duracao() end

-- Mostra no chat o último item selecionado (ou o link colado depois do comando).
function acoes.item(resto)
  local id = resto and tonumber(resto:match("item:(%d+)"))
  local alvo = ns.ultimo
  if id then
    local info = ns.InfoItem(resto:match("|H.-|h.-|h") or id)
    if not info then ns.Diga("o jogo ainda está carregando esse item. Tente de novo.") return end
    alvo = { itemID = id, info = info, vinculado = false }
  end
  if not alvo then ns.Diga("selecione um item na bolsa primeiro.") return end
  local r = ns.Veredito.Avaliar(alvo.itemID, alvo.info, alvo.vinculado, C_Item.GetItemCount(alvo.itemID) or 0)
  ns.Diga(("%s: |cffe5be5b%s|r. %s"):format(alvo.info.link, ns.Veredito.ROTULO[r.codigo][1], r.motivo))
  ns.Diga(("leilão %s%s, vendedor %s, preços %s."):format(r.leilao and ns.Dinheiro(r.leilao) or "sem preço",
    r.aVenda and (" (" .. r.aVenda .. " à venda)") or "", r.vendedor > 0 and ns.Dinheiro(r.vendedor) or "não compra", ns.Idade(r.quando)))
end

function acoes.profissoes()
  ns.Diga("nível " .. UnitLevel("player") .. ".")
  local achou
  for id, p in pairs(ns.Profissoes.Lista()) do
    achou = true
    ns.Diga(("%s: %d de %d%s"):format(p.nome, p.rank, p.max, ns.char.receitas[id] and " (receitas lidas)" or ""))
    ns.Profissoes.DizerPlano(p)
  end
  if not achou then ns.Diga("nenhuma profissão aprendida ainda.") end
  local falta = ns.Profissoes.FaltaLer()
  if #falta > 0 then ns.Diga("abra uma vez a janela de: " .. table.concat(falta, ", ") .. ". Assim leio as receitas.") end
end

-- Resumo técnico, para mandar junto quando algo der errado.
function acoes.status()
  local versao, build, _, interface = GetBuildInfo()
  local d, n = ns.Mercado.Dados(), 0
  for _ in pairs(d.preco) do n = n + 1 end
  ns.Diga(("versão %s, jogo %s.%s (%s), controle %s/%s"):format(ns.VERSAO, versao, build, interface,
    ns.ModoControle() and "ligado" or "desligado", ns.Controle.Estado()))
  ns.Diga(("mercado %s: %d itens, %s"):format(ns.Mercado.Chave(), n, ns.Idade(d.quando)))
  acoes.arvore()
  acoes.profissoes()
end

function acoes.auto()
  local o = ns.db.opcoes
  o.abrirNoLeilao = not o.abrirNoLeilao
  ns.Diga(o.abrirNoLeilao and "o painel vai abrir sozinho no leilão." or "o painel não abre mais sozinho no leilão.")
end

function acoes.reserva(resto)
  local n = tonumber(resto)
  if n and n >= 0 then ns.db.opcoes.reservaFixa = math.floor(n) elseif resto == "auto" then ns.db.opcoes.reservaFixa = nil end
  local fixa = ns.db.opcoes.reservaFixa
  ns.Diga(fixa and ("guardo %d de cada material das suas profissões. Para calcular pelas receitas: /payday reserva auto"):format(fixa)
    or "guardo de cada material o que as suas receitas pedem para subir a profissão.")
  if n or resto == "auto" then ns.Painel.Recarregar() end
end

function acoes.achados() ns.Painel.TrocarModo("achados") end
function acoes.oportunidades() ns.Painel.TrocarModo("ofertas") end
acoes.ofertas = acoes.oportunidades
function acoes.anunciados() ns.Painel.TrocarModo("anuncios") end
function acoes.vendidos() ns.Painel.TrocarModo("giro") end
function acoes.vender() ns.Painel.TrocarModo("vender") end
function acoes.tempo() for _, t in ipairs(ns.Tempo.Relatorio()) do ns.Diga(t) end end
function acoes.guia() ns.Painel.TrocarModo("guia") end
function acoes.fazer() ns.Painel.TrocarModo("fazer") end

-- /payday teto 30: achados custam no máximo 30% do seu dinheiro
function acoes.teto(resto)
  local n = tonumber(resto)
  if n and n >= 1 and n <= 100 then ns.db.opcoes.teto = math.floor(n) end
  ns.Diga(("cada achado custa até %d%% do seu dinheiro: %s agora."):format(ns.db.opcoes.teto, ns.Dinheiro(ns.Achados.Teto())))
end

-- /payday arvore 2 | arvore auto
function acoes.arvore(resto)
  local n = tonumber(resto)
  if n == 1 or n == 2 or n == 3 then ns.char.arvore = n elseif resto == "auto" then ns.char.arvore = nil end
  local pesos, qual, nome, como = ns.Equipamento.Perfil()
  if not pesos then ns.Diga("ainda não conheço a sua classe.") return end
  ns.Diga(("comparo equipamento para %s, árvore %d%s (%s)."):format(UnitClass("player"), qual, nome and " " .. nome or "", como))
end

-- Mostra o que o jogo informou do último item, para conferir com a caixinha dele.
function acoes.comparar()
  local a = ns.ultimo
  if not a or not a.info.equipavel then ns.Diga("selecione um equipamento na bolsa primeiro.") return end
  local pesos = ns.Equipamento.Perfil()
  local E = ns.Equipamento
  local conta = pesos and E.Conta(a.info.link, a.info.equipLoc, pesos)
  if not conta then ns.Diga("o jogo ainda não informou os atributos deste item.") return end
  ns.Diga(E.Para())
  ns.Diga(conta .. (E.PodeUsar(a.itemID, a.info) and "" or " Você não pode usar agora."))
  for _, espaco in ipairs(E.ESPACOS[a.info.equipLoc] or {}) do
    local usado = GetInventoryItemLink("player", espaco)
    local info = usado and ns.InfoItem(usado)
    if info then ns.Diga("Em uso: " .. (E.Conta(usado, info.equipLoc, pesos) or usado)) end
  end
  local m = ns.Equipamento.Comparar(a.itemID, a.info.link, a.info)
  ns.Diga(m and ns.Equipamento.Frase(m) or "Não é melhor que o seu.")
end

function acoes.travar() ns.Saque.Travar() end

-- /payday aviso | aviso 10 (pratas) | aviso auto | aviso desligar
function acoes.aviso(resto)
  local n = tonumber(resto)
  if n and n >= 0 then ns.db.opcoes.aviso = math.floor(n * 100)
  elseif resto == "auto" then ns.db.opcoes.aviso = "auto"
  elseif resto == "desligar" then ns.db.opcoes.aviso = "desligado" end
  if ns.db.opcoes.aviso == "desligado" then ns.Diga("aviso de saque desligado. Para ligar: /payday aviso auto")
  else ns.Diga("aviso quando o saque render pelo menos " .. ns.Dinheiro(ns.Saque.Minimo(UnitLevel("player"))) .. " a mais que no vendedor.") end
end

function acoes.ajuda()
  ns.Diga("/payday abre o painel. Também: escanear, item, anunciar, proximo, anterior, maispreco, menospreco, maisqtd, menosqtd, duracao, profissoes, status, auto, reserva auto, reserva 40, travar, aviso 10 (pratas), aviso auto, aviso desligar, achados, oportunidades, guia, anunciados, vendidos, fazer, vender, tempo, teto 50, comparar, arvore 1/2/3/auto.")
end

local function Executar(nome, resto)
  if not ns.db then return end
  local fn = acoes[nome]
  if fn then fn(resto) else acoes.ajuda() end
end

_G.PaydayAcao = Executar -- chamado pelo Bindings.xml

_G.SLASH_PAYDAY1 = "/payday"
_G.SLASH_PAYDAY2 = "/garimpo" -- nome antigo, continua valendo
_G.SlashCmdList.PAYDAY = function(texto)
  local nome, resto = (texto or ""):match("^%s*(%S*)%s*(.-)%s*$")
  Executar(nome == "" and "painel" or nome:lower(), resto)
end

_G.BINDING_NAME_PAYDAY_PAINEL = "Abrir ou fechar o painel"
_G.BINDING_NAME_PAYDAY_ESCANEAR = "Escanear o leilão"
_G.BINDING_NAME_PAYDAY_ITEM = "Ver o veredito do item no chat"
_G.BINDING_NAME_PAYDAY_PROXIMO = "Próximo item"
_G.BINDING_NAME_PAYDAY_ANTERIOR = "Item anterior"
_G.BINDING_NAME_PAYDAY_ACHADOS = "Itens para seu personagem"
_G.BINDING_NAME_PAYDAY_OFERTAS = "Oportunidades de compra"
_G.BINDING_NAME_PAYDAY_VENDIDOS = "Estatísticas: o que mais sai"
_G.BINDING_NAME_PAYDAY_FAZER = "Itens de profissão que você pode criar"
_G.BINDING_NAME_PAYDAY_ANUNCIADOS = "Itens anunciados"
_G.BINDING_NAME_PAYDAY_TRAVAR = "Travar ou destravar o item"
_G.BINDING_NAME_PAYDAY_ANUNCIAR = "Anunciar (apertar duas vezes)"

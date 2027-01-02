#!/usr/bin/env python3
"""Testes do MCP: dados inventados, o arquivo que o addon de verdade gera no simulador (Docker) e o protocolo."""
import hashlib, json, os, pathlib, re, subprocess, sys, tempfile, time, unittest
sys.dont_write_bytecode = True
AQUI = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(AQUI))
import payday_mcp as m

AGORA = int(time.time())

class Testes(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory(); self.addCleanup(t.cleanup); self.jogo = pathlib.Path(t.name); m.cache.clear()
    def gravar(self, ch, db="", guia=None, pers="1/Fulano-Reino"):
        c = self.jogo / "WTF/Account/CTA123"
        for p, s in ((c / "SavedVariables/Payday.lua", "PaydayDB = {\n%s\n}\n" % db), (c / pers / "SavedVariables/Payday.lua", "PaydayCharDB = {\n%s\n}\n" % ch)):
            p.parent.mkdir(parents=True, exist_ok=True); p.write_text(s)
        if guia:
            p = self.jogo / "Interface/AddOns/Payday_Dados/Dados.lua"; p.parent.mkdir(parents=True, exist_ok=True); p.write_text(guia)
    def chamar(self, nome, **a):
        r = m.responder({"method": "tools/call", "params": {"name": nome, "arguments": a}}, self.jogo); return r["content"][0]["text"], r["isError"]
    def tem(self, t, *p):
        for x in p: self.assertIn(x, t)

    def test_leitor(self):
        d = m.ler_lua('-- c\nA = {\n\t["x"] = -1.5, -- [1]\n\t"a\\"b\\\\n\\n", {1, 2; 3}, y = true, [7] = nil, [-2]=1e3,\n}\nB = nil\n')
        self.assertEqual(d["A"], {"x": -1.5, 1: 'a"b\\n\n', 2: {1: 1, 2: 2, 3: 3}, "y": True, -2: 1000.0})
        for ruim in ("A = {", "A = os.exit()", "A = {1", "x", "A = f{1}"):
            with self.assertRaises(ValueError, msg=ruim): m.ler_lua(ruim)
    def test_textos(self):
        self.assertEqual(m.dinheiro(12345), "1o 23p 45c"); self.assertEqual(m.dinheiro(0), "0c"); self.assertEqual(m.dinheiro(-316), "-3p 16c")
        self.assertEqual(m.limpar("|cffffd7002|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t|r 5|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"), "2o 5p")
        self.assertEqual(m.limpar("|cnIQ1:|Hitem:6368::::|h[Receita]|h|r"), "[Receita]")
    MERCADO = '["nomes"] = {[1]="Linho",[2]="Chave",[3]="Poção"}, ["mercados"] = {["1-Horde"] = {["quando"]=%d,["preco"]={[1]=100,[3]=50},["qtd"]={[1]=9},["versoes"]={}}},' % AGORA
    def test_lucro_e_prejuizo(self):
        self.gravar('''["lotes"]={[1]={{["qtd"]=2,["total"]=300,["quando"]=1},{["qtd"]=2,["total"]=100,["quando"]=2}},[2]={{["qtd"]=1,["total"]=500,["quando"]=1}},[3]={{["qtd"]=1,["total"]=10,["quando"]=1}}},
          ["vendas"]={["itens"]={["Poção"]={["qtd"]=5,["vezes"]=1,["recebido"]=900,["ultima"]=5,["comprados"]=4,["custo"]=1000,["recebidoComprados"]=720}}},
          ["anuncios"]={["quando"]=9,["itens"]={{["itemID"]=2,["qtd"]=1,["preco"]=194,["vendido"]=true},{["itemID"]=1,["qtd"]=1,["preco"]=1}}}''', self.MERCADO)
        t, e = self.chamar("lucro_e_prejuizo"); self.assertFalse(e)
        self.tem(t, "Poção: PREJUÍZO de 2p 80c", "Resultado somado: -2p 80c", "1 x Chave: PREJUÍZO de 3p 16c. Custou 5p, deve receber 1p 84c",
                 "4 x Linho: pagou 1p cada, hoje o menor preço é 1p. Vendendo agora: PREJUÍZO de 20c", "1 x Poção: pagou 10c cada, hoje o menor preço é 50c. Vendendo agora: lucro de 37c", "NÃO ENTRA NA CONTA", "Arquivo do jogo salvo em")
        self.assertEqual(t.count("Chave"), 1, "vendido sai do que está em aberto"); self.assertLess(t.index("4 x Linho"), t.index("1 x Poção: pagou"), "a maior perda primeiro")
    def test_nota_ja_lida_nao_conta_duas_vezes(self):
        self.gravar('["lotes"]={[2]={{["qtd"]=1,["total"]=500,["quando"]=1}}},["vendas"]={["itens"]={["Chave"]={["qtd"]=1,["vezes"]=1,["recebido"]=184,["ultima"]=10}}},["anuncios"]={["quando"]=9,["itens"]={{["itemID"]=2,["qtd"]=1,["preco"]=194,["vendido"]=true}}}', self.MERCADO)
        self.assertNotIn("NÃO LIDA", self.chamar("lucro_e_prejuizo")[0])
    def test_arquivo_antigo_usa_a_ultima_compra(self):
        self.gravar('["compras"]={[1]={["qtd"]=5,["total"]=500,["quando"]=10},[3]={["qtd"]=1,["total"]=9,["quando"]=10}},["vendas"]={["itens"]={["Linho"]={["qtd"]=2,["vezes"]=1,["recebido"]=1,["ultima"]=20},["Poção"]={["qtd"]=2,["vezes"]=1,["recebido"]=1,["ultima"]=20}}}', self.MERCADO)
        t = self.chamar("lucro_e_prejuizo")[0]; self.tem(t, "3 x Linho"); self.assertNotIn("x Poção", t)
        t, e = self.chamar("o_que_vender"); self.assertFalse(e); self.tem(t, "0.9.33", "/reload")
    def test_comprar_filtra_como_a_tela(self):
        o = '{["itemID"]=%d,["qtd"]=%d,["custo"]=100,["ganho"]=%d,["visto"]=%d,["revenda"]=9,["grupo"]="%s",["confianca"]="forte"%s},'
        g = ',["guia"]={["dia"]=9}'
        itens = o % (1, 7, 50, AGORA, "a", g) + o % (1, 3, 20, AGORA, "a", g) + o % (2, 1, 90, AGORA, "b", "") + o % (3, 1, 90, AGORA - 49 * 3600, "c", g)
        self.gravar('["ofertas"]={["mercado"]="1-Horde",["itens"]={%s}}' % itens, self.MERCADO, "PaydayGuiaDados = { regiao = \"us\", quando = %d, itens = {\n[1]={40,60,0.500,12.000},\n} }" % (AGORA - 5 * 86400))
        t = self.chamar("o_que_comprar")[0]; self.tem(t, "7 x Linho", "Estão velhos", "TradeSkillMaster"); self.assertNotIn("3 x Linho", t); self.assertNotIn("Chave", t); self.assertNotIn("Poção", t)
        t = self.chamar("preco_de_item", item="LINHO")[0]; self.tem(t, "menor preço 1p cada, 9 à venda; sobram 95c", "venda média 40c", "50% dos anúncios")
        self.tem(self.chamar("preco_de_item", item="pocao")[0], "Poção (item 3)"); self.tem(self.chamar("preco_de_item", item="999")[0], "não estava à venda"); self.assertTrue(self.chamar("preco_de_item")[1])
    def test_erros_sao_claros_e_sem_nomes(self):
        t, e = self.chamar("resumo"); self.assertTrue(e); self.tem(t, "não achei")
        self.gravar('["lotes"] = {'); t, e = self.chamar("resumo"); self.assertTrue(e); self.tem(t, "incompleto")
        m.cache.clear(); self.gravar('["vendas"]={["itens"]={["x"]=3}}', self.MERCADO); t, e = self.chamar("resumo"); self.assertTrue(e)
        self.gravar("", self.MERCADO); self.gravar("", self.MERCADO, pers="1/Outro-Reino")
        for f in m.FERRAMENTAS:
            t, e = self.chamar(f, item="Linho"); self.assertFalse(e, t); self.tem(t, "2 personagens")
            for n in ("Fulano", "Outro", "CTA123"): self.assertNotIn(n, t)
    def test_mudou_o_arquivo_le_de_novo(self):
        self.gravar("", self.MERCADO); self.tem(self.chamar("preco_de_item", item="1")[0], "preço 1p cada")
        self.gravar("", self.MERCADO.replace("[1]=100", "[1]=2222")); self.tem(self.chamar("preco_de_item", item="1")[0], "22p 22c")

    def test_protocolo(self):
        self.gravar("", self.MERCADO)
        antes = {p: (hashlib.sha1(p.read_bytes()).digest(), p.stat().st_mtime_ns) for p in self.jogo.rglob("*") if p.is_file()}
        pedidos = [{"id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18"}}, {"method": "notifications/initialized"}, {"id": 2, "method": "tools/list"}, {"id": "x", "method": "ping"},
                   {"id": 3, "method": "nada"}, {"id": 4, "method": "tools/call", "params": {"name": "apagar"}}] + [{"id": 10 + i, "method": "tools/call", "params": {"name": f, "arguments": {"item": "poção"}}} for i, f in enumerate(m.FERRAMENTAS)]
        r = subprocess.run([sys.executable, str(AQUI / "payday_mcp.py"), str(self.jogo)], input="\n".join(map(json.dumps, pedidos)) + "\nlixo\n", capture_output=True, text=True, env={**os.environ, "LC_ALL": "C"}, encoding="utf-8")
        s = [json.loads(l) for l in r.stdout.splitlines()]; self.assertEqual(r.stderr, "")
        self.assertEqual([x["id"] for x in s], [1, 2, "x", 3, 4, 10, 11, 12, 13, 14, None]); self.assertEqual(s[0]["result"]["protocolVersion"], "2025-06-18")
        self.assertEqual(len(s[1]["result"]["tools"]), 5); self.assertTrue(all(x["annotations"]["readOnlyHint"] for x in s[1]["result"]["tools"])); self.assertEqual(s[3]["error"]["code"], -32601); self.assertIn("error", s[4])
        depois = {p: (hashlib.sha1(p.read_bytes()).digest(), p.stat().st_mtime_ns) for p in self.jogo.rglob("*") if p.is_file()}
        self.assertEqual(antes, depois, "não pode mexer nos arquivos")
    def test_so_leitura_e_sem_internet(self):
        f = (AQUI / "payday_mcp.py").read_text()
        for x in ("write_text", "write_bytes", "unlink", "mkdir", "open(caminho", "socket", "urllib", "subprocess", "eval(", "exec("): self.assertNotIn(x, f)

    def test_com_o_que_o_addon_gera(self):
        """Roda o addon no simulador, salva como o jogo salvaria e lê com o MCP."""
        raiz = AQUI.parent; d = self.jogo / "addon"
        import shutil
        for x in ("Payday", "testes"): shutil.copytree(raiz / x, d / x)
        s = (d / "testes/testes.lua").read_text(); cab = s[:s.index('T("scan completo')]
        (d / "testes/testes.lua").write_text(cab + r'''
local S, ns = novo()
S.G.PaydayGuiaDados = { regiao = "us", quando = S.G.time(), itens = { [2589] = { 100, 120, 0.6, 400 } } }
S.G.GOLD_AMOUNT_TEXTURE = "%d|TInterface\\MoneyFrame\\UI-GoldIcon:%d:%d:2:0|t" S.G.SILVER_AMOUNT_TEXTURE = "%d|TInterface\\MoneyFrame\\UI-SilverIcon:%d:%d:2:0|t" S.G.COPPER_AMOUNT_TEXTURE = "%d|TInterface\\MoneyFrame\\UI-CopperIcon:%d:%d:2:0|t"
abrir(S) escanear(S) S.bolsa[1] = { id = 2447, n = 50 } S.bolsa[2] = { id = 903, n = 20 }
ns.Compras.Gastar(903, "Água", 20, 1200, S.G.time()) ns.Compras.Gastar(2589, "Tecido de Linho", 10, 1000, S.G.time())
S.correio = { { "Tecido de Linho", 640, 16, 30, 608, 0, 32 } } S.evento("MAIL_INBOX_UPDATE")
S.evento("AUCTION_HOUSE_CLOSED") S.passar(6) S.evento("PLAYER_LOGOUT")
local function grava(v)
  if type(v) ~= "table" then return type(v) == "string" and ("%q"):format(v):gsub("\\\n", "\\n") or tostring(v) end
  local t = {} for k, x in pairs(v) do t[#t + 1] = "[" .. (type(k) == "string" and ("%q"):format(k) or tostring(k)) .. "] = " .. grava(x) .. ",\n" end
  return "{\n" .. table.concat(t) .. "}"
end
return "@@PaydayDB = " .. grava(ns.db) .. "\n@@PaydayCharDB = " .. grava(ns.char) .. "\n@@"
''')
        r = subprocess.run([sys.executable, "testes/rodar.py"], cwd=d, capture_output=True, text=True).stdout
        self.assertEqual(r.count("@@"), 3, r[:500]); _, db, ch, _ = r.split("@@")
        self.gravar("", "", "PaydayGuiaDados = { regiao = \"us\", quando = %d, itens = {\n[2589]={100,120,0.600,400.000},\n} }" % AGORA)
        c = self.jogo / "WTF/Account/CTA123"; (c / "SavedVariables/Payday.lua").write_text(db); (c / "1/Fulano-Reino/SavedVariables/Payday.lua").write_text(ch)
        t, e = self.chamar("o_que_vender"); self.assertFalse(e, t)
        self.tem(t, "ANUNCIAR (1)\n- 50 x Botão-da-paz; leilão 50c cada, sobram 23p 50c pelos 50", "ESPERAR (1)\n- 20 x Água", "você pagou 60c cada", "Você pagou 60c cada. Vender agora dá prejuízo de 35c cada")
        self.assertNotIn("|", t)
        t, e = self.chamar("lucro_e_prejuizo"); self.assertFalse(e, t); self.tem(t, "Tecido de Linho: PREJUÍZO de 6p 20c. Vendeu 10 por 3p 80c, que custaram 10p", "20 x Água: pagou 60c cada")
        t, e = self.chamar("o_que_comprar"); self.assertFalse(e, t); self.tem(t, "Tecido de Linho: compre até 45c cada", "conta vender por 60c", "espere baixar, menor preço 60c", "60% dos anúncios")
        t, e = self.chamar("resumo"); self.assertFalse(e, t); self.tem(t, "Ouro: 10o. Nível 16")

if __name__ == "__main__":
    unittest.main()

#!/usr/bin/env python3
"""Testa o atualizar_guia.py com dados inventados, sem internet."""
import pathlib, sys, tempfile, unittest
from unittest import mock
sys.dont_write_bytecode = True
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
import atualizar_guia as g

CAB = "itemId,name,marketValue,historical,avgSalePrice,saleRate,soldPerDay,updatedAt\n"
def csv(n=1000, extra=""):
    return CAB + "".join('%d,"Item, %d",70,80,50.4,0.6,12.5,2027-01-01T08:40:14Z\n' % (i, i) for i in range(1, n + 1)) + extra

class Testes(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory(); self.addCleanup(t.cleanup)
        self.addons = pathlib.Path(t.name) / "_forever_/Interface/AddOns"; self.addons.mkdir(parents=True); self.dados = self.addons / "Payday_Dados/Dados.lua"
    def rodar(self, resposta, regiao="us"):
        with mock.patch.object(g, "baixar", side_effect=resposta if isinstance(resposta, Exception) else None, return_value=resposta) as b:
            r = g.atualizar(self.addons, regiao); self.pediu = b.call_args[0]; return r
    def test_primeira_e_seguintes(self):
        self.assertIn("Feche e abra", self.rodar((csv(), '"abc"')))
        lua = self.dados.read_text()
        self.assertIn("[7]={50,70,0.600,12.500},", lua); self.assertIn("quando = 1798792814", lua)
        self.assertIn("Dados.lua", (self.addons / "Payday_Dados/Payday_Dados.toc").read_text())
        self.assertIn("Nada mudou", self.rodar(None)); self.assertEqual(self.pediu[1], '"abc"'); self.assertEqual(self.dados.read_text(), lua)
        self.assertIn("/reload", self.rodar((csv(), '"def"')))
        self.rodar((csv(), ""), "eu"); self.assertEqual(self.pediu[1], "", "outra região baixa de novo"); self.assertIn("/eu/", self.pediu[0])
    def test_falha_mantem_o_antigo(self):
        self.rodar((csv(), '"abc"')); antes = self.dados.read_text()
        for ruim in ((csv(10), ""), ("<html>", ""), (csv().replace("saleRate", "x"), ""), g.Erro("rede")):
            with self.assertRaises(g.Erro): self.rodar(ruim)
            self.assertEqual(self.dados.read_text(), antes)
    def test_nada_do_arquivo_vira_codigo(self):
        mau = '2000,x,70,80,50,os.exit(),1,2027-01-01T08:40:14Z\n"2001]=os",x,1,1,1,1,1,2027-01-01T08:40:14Z\n2002,x,1,1,nan,1,1,2027-01-01T08:40:14Z\n'
        self.rodar((csv(extra=mau), '"a"\nos.exit()')); lua = self.dados.read_text()
        self.assertNotIn("os", lua.split("itens = {")[1]); self.assertNotIn("exit", lua); self.assertNotIn("[2002]", lua)
    def test_pasta_errada(self):
        with self.assertRaises(g.Erro): g.atualizar(self.addons / "nao", "us")
        with self.assertRaises(g.Erro): g.atualizar(self.addons.parent, "us")
    def test_aceita_a_pasta_do_jogo(self):
        with mock.patch.object(g, "baixar", return_value=(csv(), "")): g.atualizar(self.addons.parent.parent, "us")
        self.assertTrue(self.dados.exists()); self.assertEqual([p.name for p in self.addons.parent.parent.iterdir()], ["Interface"])

if __name__ == "__main__":
    unittest.main()

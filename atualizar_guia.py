#!/usr/bin/env python3
"""Baixa os preços públicos do TradeSkillMaster e grava o addon Payday_Dados, que o Payday lê.

  python3 atualizar_guia.py                         (Mac, pasta padrão do jogo)
  python3 atualizar_guia.py "/caminho/_forever_"    (Linux ou outra pasta; também aceita a AddOns)
  python3 atualizar_guia.py --regiao eu             (Europa; o padrão é us)

Pricing data from TradeSkillMaster, https://tradeskillmaster.com
Termos: https://tradeskillmaster.com/public-data. Os dados não podem ser republicados em massa:
a pasta Payday_Dados é só sua e não entra neste repositório.
"""
import argparse, csv, datetime, io, math, os, pathlib, re, sys, tempfile, urllib.error, urllib.request

MAC = "/Applications/World of Warcraft/_forever_"
URL = "https://public-data.tradeskillmaster.com/forever/{}/region/items.csv"
COLUNAS = ("itemId", "marketValue", "avgSalePrice", "saleRate", "soldPerDay", "updatedAt")
MINIMO, LIMITE = 1000, 30_000_000  # itens para o arquivo ser confiável; bytes que aceito baixar
TOC = """## Interface: 16001
## Title: Payday: dados de venda
## Notes: Pricing data from TradeSkillMaster (tradeskillmaster.com). Gerado por atualizar_guia.py.

Dados.lua
"""


class Erro(Exception):
    pass


def numero(texto):
    n = float(texto or 0)
    if not math.isfinite(n) or n < 0:
        raise ValueError(texto)
    return n


def gerar(texto, regiao, etag=""):
    """CSV do TSM -> conteúdo do Dados.lua. Só números entram no Lua: nada do arquivo vira código."""
    linhas = csv.DictReader(io.StringIO(texto))
    falta = [c for c in COLUNAS if c not in (linhas.fieldnames or [])]
    if falta:
        raise Erro("o formato do arquivo do TSM mudou (falta: %s)" % ", ".join(falta))
    itens, quando = {}, 0
    for l in linhas:
        try:
            venda, mercado = round(numero(l["avgSalePrice"])), round(numero(l["marketValue"]))
            itens[int(l["itemId"])] = "{%d,%d,%.3f,%.3f}" % (venda, mercado, numero(l["saleRate"]), numero(l["soldPerDay"]))
            hora = datetime.datetime.strptime(l["updatedAt"][:19], "%Y-%m-%dT%H:%M:%S")
            quando = max(quando, int(hora.replace(tzinfo=datetime.timezone.utc).timestamp()))
        except (ValueError, TypeError):
            continue
    if len(itens) < MINIMO or not quando:
        raise Erro("o arquivo do TSM veio incompleto (%d itens)" % len(itens))
    etag = etag if re.fullmatch(r'(W/)?"[\w.-]+"', etag or "") else ""
    corpo = "\n".join("[%d]=%s," % (i, itens[i]) for i in sorted(itens))
    return ("-- etag %s %s\n-- Pricing data from TradeSkillMaster, https://tradeskillmaster.com\n"
            "-- item = { venda média, valor de mercado, taxa de venda, vendas por dia }\n"
            'PaydayGuiaDados = { regiao = "%s", quando = %d, itens = {\n%s\n} }\n') % (regiao, etag, regiao, quando, corpo), len(itens), quando


def baixar(url, etag):
    """Devolve (texto, etag), ou None se o arquivo não mudou desde a última vez."""
    pedido = urllib.request.Request(url, headers={"User-Agent": "guide-updater/1.0"})
    if etag:
        pedido.add_header("If-None-Match", etag)
    try:
        with urllib.request.urlopen(pedido, timeout=60) as r:
            dados = r.read(LIMITE + 1)
            if len(dados) > LIMITE:
                raise Erro("o arquivo do TSM veio grande demais")
            return dados.decode("utf-8"), r.headers.get("ETag", "")
    except urllib.error.HTTPError as e:
        if e.code == 304:
            return None
        raise Erro("o TSM respondeu com erro %d" % e.code)
    except (OSError, UnicodeDecodeError) as e:
        raise Erro("não consegui baixar os dados (%s)" % e)


def gravar(caminho, texto):
    """Troca o arquivo inteiro de uma vez: se algo falhar no meio, o antigo continua valendo."""
    fd, temp = tempfile.mkstemp(dir=caminho.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(texto)
        os.chmod(temp, 0o644)
        os.replace(temp, caminho)
    except BaseException:
        os.unlink(temp)
        raise


def atualizar(addons, regiao):
    addons = pathlib.Path(addons).expanduser()
    if (addons / "Interface/AddOns").is_dir():
        addons = addons / "Interface/AddOns"
    elif addons.name != "AddOns" and not (addons / "Payday").is_dir():
        raise Erro("não achei Interface/AddOns em %s. Indique a pasta _forever_ do jogo" % addons)
    if not addons.is_dir():
        raise Erro("pasta não encontrada: %s" % addons)
    pasta = addons / "Payday_Dados"
    dados, primeira = pasta / "Dados.lua", not (pasta / "Payday_Dados.toc").exists()
    etag = ""
    if dados.exists() and not primeira:
        with open(dados, encoding="utf-8", errors="replace") as f:
            m = re.match(r"-- etag (\w+) (\S+)$", f.readline().strip())
        if m and m.group(1) == regiao:
            etag = m.group(2)
    veio = baixar(URL.format(regiao), etag)
    if veio is None:
        return "Você já tem os dados mais novos. Nada mudou."
    lua, n, quando = gerar(veio[0], regiao, veio[1])
    pasta.mkdir(exist_ok=True)
    gravar(dados, lua)
    gravar(pasta / "Payday_Dados.toc", TOC)
    hora = datetime.datetime.fromtimestamp(quando).strftime("%d/%m às %H:%M")
    depois = "Feche e abra o jogo: é a primeira vez." if primeira else "No jogo, digite /reload."
    return "Pronto: %d itens, dados de %s.\n%s" % (n, hora, depois)


if __name__ == "__main__":
    a = argparse.ArgumentParser(description="Atualiza os dados de venda que o Payday usa.")
    a.add_argument("addons", nargs="?", default=os.environ.get("PAYDAY_WOW") or MAC, help="pasta _forever_ do jogo, ou a Interface/AddOns dela. Também vale a variável PAYDAY_WOW")
    a.add_argument("--regiao", choices=("us", "eu"), default="us")
    a = a.parse_args()
    try:
        print(atualizar(a.addons, a.regiao))
    except (Erro, OSError) as e:
        sys.exit("Não deu certo: %s.\nOs dados que você já tinha continuam valendo." % e)

#!/usr/bin/env python3
"""Roda os testes no Lua 5.1 que vem dentro do Redis (Docker), sem rede.
O Redis não deixa criar variáveis globais, então cada arquivo recebe as do jogo como locais."""
import re, subprocess, sys, pathlib
raiz = pathlib.Path(__file__).resolve().parent.parent
arquivos = [l.strip() for l in (raiz/"Payday/Payday.toc").read_text().splitlines() if l.strip().endswith(".lua")]
sim = (raiz/"testes/simulado.lua").read_text()
def longa(s):
    n = "=" * 6
    return f"[{n}[\n{s}]{n}]"
def montar():
    partes = ["local function carregar(fonte, nome) local f, e = loadstring(fonte, nome) if not f then error(e) end return f end",
              f"local simulado = {longa(sim)}", "local fontes = {}"]
    definidos = sorted(set(re.findall(r"\bG\.([A-Za-z_]\w*)", sim)) | {"C_GameRules","AuctionHouseUtil","InputIconTextureSetUtility"})
    for a in arquivos:
        cod = (raiz/"Payday"/a).read_text()
        usados = [n for n in definidos if re.search(rf"(?<![\w.]){n}\b", cod)]
        # recebe (G, ADDON, ns); _G vira a tabela do simulado. Tudo na primeira linha, para manter a numeração.
        cab = "local _G = (...) " + "".join(f"local {n} = _G.{n} " for n in usados) + "return (function(...) "
        partes.append(f"fontes[#fontes+1] = {{ {a!r}, {longa(cab + cod + chr(10) + 'end)(select(2, ...))')} }}")
    partes.append("""
local function novo()
  local S = carregar(simulado, "=simulado")()
  local ns = {}
  for _, f in ipairs(fontes) do carregar(f[2], "=" .. f[1])(S.G, "Payday", ns) end
  S.evento("ADDON_LOADED", "Payday")
  return S, ns
end""")
    partes.append(f"return carregar({longa((raiz/'testes/testes.lua').read_text())}, '=testes')(novo)")
    return "\n".join(partes)
script = montar()
cmd = "redis-server --save '' --daemonize yes >/dev/null; sleep 1; cat > /tmp/t.lua; redis-cli --raw --eval /tmp/t.lua"
r = subprocess.run(["docker","run","--rm","-i","--network","none","redis:7-alpine","sh","-c",cmd], input=script.encode(), capture_output=True)
saida = r.stdout.decode() + r.stderr.decode()
print(saida)
sys.exit(0 if ", 0 falharam" in saida else 1)

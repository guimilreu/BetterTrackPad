<p align="center">
  <img src="docs/icon.png" width="128" alt="">
</p>

<h1 align="center">BetterTrackPad</h1>

<p align="center">As bordas e os cantos do trackpad do Mac viram controles, e a tela mostra onde está o seu dedo.</p>

![O controle de volume aberto na borda direita da tela, em 80%](docs/volume.png)

**Encostar mostra. Pressionar usa. Levantar o dedo nunca faz nada.**

Encoste na borda direita e o volume aparece na borda da tela, na mesma altura do dedo. Só quando você aperta o trackpad, até sentir o clique, o controle passa a valer. Por isso nada dispara sem querer.

## O que dá para fazer

| | |
| --- | --- |
| ![](docs/apps.png) | ![](docs/window.png) |
| **Trocar de app ou de aba.** Deslize por uma borda até o que você quer e pressione. | **Posicionar a janela.** Segure um canto e deslize: o trackpad inteiro representa a tela. |
| ![](docs/fan.png) | ![](docs/map.png) |
| **Abrir um leque de atalhos.** Quatro ações num canto só. | **Lembrar onde está cada coisa.** Pare o dedo num controle por um segundo e o mapa do trackpad sobe na tela. |

São 27 ações para pôr em qualquer borda, canto ou no meio do trackpad:

- **Deslizar:** volume, brilho, microfone, luz do teclado, linha do tempo, rolagem e zoom. Afaste o dedo da borda durante o ajuste para um controle mais fino.
- **Escolher:** apps abertos, abas, leque de atalhos e posição da janela.
- **Fazer:** tocar ou pausar, próxima faixa, faixa anterior, silenciar som ou microfone, capturar tela ou área, Mission Control, mostrar mesa, modo escuro, Não Perturbe e bloquear tela.
- **Do seu jeito:** abrir um app, abrir um endereço, apertar um atalho de teclado ou rodar um atalho do app Atalhos.

Na tela **Montar**, arraste os controles para onde quiser e mude o tamanho deles. Cada app pode ter a sua montagem: nos navegadores, por exemplo, a borda de cima já vem com as abas.

![A tela Montar: o trackpad no centro com o volume escolhido, os apps em cima e os controles embaixo](docs/setup.png)

## Instalar

Precisa do macOS 14 ou mais novo e de um trackpad: o do MacBook ou um Magic Trackpad.

### App pronto

1. Baixe o `BetterTrackPad.zip` em [Releases](https://github.com/guimilreu/BetterTrackPad/releases) e arraste o app para a pasta Aplicativos. Se ainda não houver uma versão publicada, compile como explicado abaixo.
2. Abra o app. Ele não é assinado com um certificado pago da Apple, então o macOS bloqueia a primeira abertura. Vá em **Ajustes do Sistema → Privacidade e Segurança** e clique em **Abrir Mesmo Assim**.
3. Dê a permissão de **Acessibilidade** quando o app pedir. As boas-vindas continuam sozinhas.

### Compilar

Precisa do Xcode 26 ou mais novo.

```bash
git clone https://github.com/guimilreu/BetterTrackPad.git
cd BetterTrackPad
scripts/build-app.sh
open build/BetterTrackPad.app
```

### Depois de atualizar

Sem o certificado, o macOS trata cada versão como um app diferente e a permissão deixa de valer. Em **Ajustes do Sistema → Privacidade e Segurança → Acessibilidade**, remova o BetterTrackPad da lista com o botão **–** e dê a permissão de novo.

## Privacidade

O app não acessa a internet, não coleta nada e não tem conta. A permissão de Acessibilidade serve para:

- ficar com o clique dado num controle, em vez de entregá-lo ao app de trás;
- segurar o cursor durante um ajuste;
- mover janelas e ler o nome das abas da janela da frente;
- enviar os atalhos de teclado que você configurar.

Para não reagir à palma da mão enquanto você digita, o app pergunta ao sistema há quanto tempo foi a última tecla. Ele nunca lê qual foi.

A montagem fica em `~/Library/Application Support/BetterTrackPad/config.json` e pode ser exportada para outro Mac.

## Limites conhecidos

- O macOS não oferece uma forma pública de ler os toques do trackpad fora do próprio app. O BetterTrackPad usa o framework privado `MultitouchSupport`, e outros para brilho, luz do teclado e modo escuro. Uma atualização do macOS pode mudar isso. Se o formato dos toques mudar, o app percebe e desliga a leitura em vez de agir errado.
- Pelo mesmo motivo, ele não pode estar na App Store.
- O brilho vale para telas da Apple. Monitores de outras marcas não respondem a esse controle.
- A linha do tempo ajusta o tempo exato no Music e no Spotify. Nos outros apps, ela aperta as setas ← e →.

## Desenvolver

| Pasta | O que tem |
| --- | --- |
| `Sources/TrackpadCore` | Gestos, montagem, molas e calor. Lógica pura, sem depender do Mac. |
| `Sources/BetterTrackPad/Input` | Leitura do sensor, vibração, clique e cursor. |
| `Sources/BetterTrackPad/Actions` | O que cada controle faz no sistema. |
| `Sources/BetterTrackPad/Overlay` | O desenho na tela, em Metal. |
| `Sources/BetterTrackPad/Settings` | Montar, ajustes e boas-vindas. |

O projeto não tem dependências externas.

```bash
swift test                                  # lógica, desenho e janelas
SNAPSHOTS=/tmp swift test                   # também salva imagens de cada tela
BTP_LIVE=1 swift test --no-parallel         # mexe no Mac de verdade: volume, brilho, cursor
```

Para pedir uma ação nova ou relatar um problema, abra uma [issue](https://github.com/guimilreu/BetterTrackPad/issues). Se for sobre toques, diga o modelo do Mac e a versão do macOS.

## Licença

[MIT](LICENSE)

---
name: eli15
description: 指定したトピックを、賢い 15 歳に向けて、絵が中心の 1 ページの HTML でゼロから説明する
argument-hint: "[topic]"
disable-model-invocation: true
allowed-tools:
  - Write
  - Artifact
  - Skill
---

# eli15

その分野を何も知らない賢い 15 歳に、HTML artifact で説明する。絵は大きく、言葉は少なく。まず平易な言葉で語り、正式な用語は絵が意味を伝えたあとに出す。

Topic: $ARGUMENTS

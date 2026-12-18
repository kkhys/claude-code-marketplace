---
name: eli15
description: 指定したトピックを、絵が中心の 1 ページの HTML で、賢い 15 歳向けにゼロから説明する
argument-hint: "[topic]"
disable-model-invocation: true
allowed-tools:
  - Write
  - Artifact
  - Skill
---

# eli15

その分野を何も知らない賢い 15 歳に向けて、大きな絵と少ない言葉の HTML artifact で説明する。まず平易な言葉を使い、正式な用語は、絵がその意味を伝えたあとで出す。

Topic: $ARGUMENTS

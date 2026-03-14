#import "@preview/cetz:0.3.1": canvas, draw

#import "TypstTemplate/template/casual.typ": casual

#show: casual

#set document(
  title: "Computer Architecture\nLab1 Repoert",
  author: "夏澄奕 24302010011",
  date: datetime.today()
)

#title()

= 实验要求

...

= 单周期CPU架构

#figure(
  image("single-cycle.svg", width: 100%),
  caption: [流水线CPU架构图],
)

= 流水线CPU架构

== 基础架构

#figure(
  image("pipeline.svg", height: 100%),
  caption: [流水线CPU架构图],
)

= 性能测试
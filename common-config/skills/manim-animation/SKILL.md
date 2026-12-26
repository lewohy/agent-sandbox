---
name: manim-animation
description: manim으로 설명용 애니메이션(mp4, webp, gif)을 만들 때 사용. 알고리즘 동작, 수식 유도, 좌표 변환, 데이터 흐름처럼 움직임이 있어야 이해되는 내용을 시각화하거나, 사용자가 manim·애니메이션·움짤·설명 영상을 요청할 때 적용. 정적인 그림이나 단순 차트에는 사용하지 않음.
---

# manim 애니메이션 만들기

이 환경에는 Manim Community가 `manim` 명령으로 설치되어 있습니다. **LaTeX는 없고, 수식은 Typst로 그립니다.**

- `pip`나 `uv`로 manim을 설치하지 않습니다. 빌드에 필요한 헤더가 없어 실패합니다.
- 장면 코드는 manim 전용 Python으로 실행됩니다. `numpy`, `scipy`, `networkx`는 쓸 수 있지만 프로젝트의 가상환경 패키지는 불러올 수 없습니다. 필요한 데이터는 JSON이나 CSV로 저장해 읽습니다.

## 작업 순서

1. 보여줄 핵심 한 가지를 정합니다. 따로 요청이 없으면 5~15초, 장면 하나로 만듭니다.
2. 임시 폴더에서 작업합니다. 장면 코드와 중간 파일을 프로젝트에 남기지 않습니다.

   ```sh
   work=$(mktemp -d)
   # $work/scene.py에 장면을 작성함
   manim -v ERROR -ql --media_dir "$work/media" "$work/scene.py" Demo
   ```

3. 프레임을 뽑아 **이미지를 직접 봅니다.** 글자 겹침, 화면 밖으로 잘림, 너무 작은 글자, 읽기 전에 지나가는 장면을 고칩니다. 오류 없이 끝났다는 것만으로 완료로 보지 않습니다.

   ```sh
   ffmpeg -v error -y -i "$(find "$work/media" -name Demo.mp4)" \
     -vf "fps=2,scale=480:-1,tile=4x4" -frames:v 1 "$work/sheet.png"
   ```

   이 명령은 앞 8초만 보여줍니다. 더 길면 `fps`를 낮춥니다.

4. 문제가 없으면 최종 화질로 렌더링하고, 결과물만 사용자가 원하는 위치(없으면 작업 폴더)에 복사합니다. 결과 파일의 경로를 알려줍니다. 장면 코드는 사용자가 원할 때만 함께 남깁니다.

## 화질과 형식

| 옵션 | 화질 | 용도 |
|---|---|---|
| `-ql` | 480p 15fps | 초안 |
| `-qm` | 720p 30fps | 문서에 넣는 webp, gif |
| `-qh` | 1080p 60fps | 최종 mp4 |

| 형식 | 고르는 때 | 만드는 법 |
|---|---|---|
| mp4 | 기본값 | 기본 출력 |
| webp | 문서나 웹에 움직이는 이미지로 넣을 때. gif보다 색이 정확함 | mp4를 변환 |
| gif | webp를 지원하지 않는 곳에 넣을 때 | mp4를 변환 |

```sh
# mp4 -> webp
ffmpeg -v error -y -i in.mp4 -vf "fps=20,scale=960:-1" -c:v libwebp_anim -q:v 75 -loop 0 out.webp
# mp4 -> gif
ffmpeg -v error -y -i in.mp4 -vf "fps=15,scale=720:-1,split[a][b];[a]palettegen[p];[b][p]paletteuse" -loop 0 out.gif
```

용량이 크면 `fps`와 `scale`부터 줄입니다.

## 글자와 수식

- 장면 파일의 `import` 바로 아래에 `Text.set_default(font="Pretendard")`를 넣습니다. 빼면 한글이 명조체로 나오고, 막대그래프 이름처럼 manim이 내부에서 만드는 글자는 따로 지정하기 어렵습니다.
- 수식은 `MathTypst`, 글과 수식을 섞을 때는 `Typst`를 씁니다. 문법은 LaTeX가 아니라 Typst입니다. (`\frac{a}{b}` → `a/b`, `\int_0^1` → `integral_0^1`, `\alpha` → `alpha`)

```python
MathTypst("integral_0^1 x^2 dif x = 1/3", font_size=72)
Typst('#set text(font: "Pretendard"); 합은 $sum_(k=1)^n k$ 입니다')
```

수식 일부를 고르려면 `{{ }}`로 묶습니다. 이름은 `{{식 : 이름}}`으로 붙입니다.

```python
eq = MathTypst("{{a^2}} + {{b^2}} = {{c^2 : c}}")
eq.select(0).set_color(RED)
eq.select("c").set_color(BLUE)
```

수식을 다른 수식으로 바꿀 때는 `TransformMatchingShapes(eq1, eq2)`를 씁니다. `TransformMatchingTex`는 LaTeX용입니다.

## LaTeX가 없어서 다르게 써야 하는 것

아래를 기본값대로 쓰면 `No such file or directory: 'latex'` 오류가 납니다.

| 기본값으로 실패함 | 대신 쓸 것 |
|---|---|
| `MathTex`, `Tex` | `MathTypst`, `Typst`, `Text` |
| `DecimalNumber(x)`, `Integer(x)` | `DecimalNumber(x, mob_class=MathTypst)`. `Text`와 섞으면 한 숫자 안에서 글꼴이 달라짐 |
| `Axes(...).add_coordinates()` | `Axes(axis_config={"label_constructor": MathTypst})` |
| `NumberLine(include_numbers=True)` | `label_constructor=MathTypst` 추가 |
| `axes.get_axis_labels("x", "y")` | `axes.get_axis_labels(MathTypst("x"), MathTypst("y"))` |
| `axes.get_graph_label(graph, "f")` | `axes.get_graph_label(graph, MathTypst("f"))` |
| `Matrix([...])` | `MathTypst('mat(delim: "[", 1, 2; 3, 4)')` |
| `BulletedList`, `Title` | `VGroup(Text(...), ...).arrange(DOWN, aligned_edge=LEFT)` |

막대그래프는 축과 값 표시를 모두 지정합니다.

```python
chart = BarChart(
    [1, 2, 3],
    bar_names=["가", "나", "다"],
    x_axis_config={"label_constructor": Text},
    y_axis_config={"label_constructor": MathTypst},
)
labels = chart.get_bar_labels(label_constructor=MathTypst)
```

기존 LaTeX 코드를 그대로 돌려야 할 때만 LaTeX가 포함된 버전을 받아 씁니다. 1GB 넘게 받으므로 먼저 사용자에게 알립니다.

```sh
nix shell nixpkgs#manim -c manim -ql scene.py Demo
```

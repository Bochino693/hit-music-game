extends RefCounted
## Classificacao indicativa (faixa etaria) de cada musica.
##
## No catalogo a musica traz:
##   "rating": { "age": "16", "descriptors": ["Violência", "Sangue"] }
##
## Idades aceitas: L, 10, 12, 14, 16, 18. Sem o campo, a musica e
## tratada como LIVRE. As cores seguem o padrao que o publico brasileiro
## ja reconhece (verde, azul, amarelo, laranja, vermelho, preto), para o
## selo ser lido de longe sem precisar de legenda.

const IDADES: Array[String] = ["L", "10", "12", "14", "16", "18"]

## A partir desta idade o jogo mostra o aviso por extenso antes da
## partida, alem do selo.
const IDADE_DE_AVISO: int = 14


static func idade(song: Dictionary) -> String:
	var bruto: Variant = song.get("rating", {})
	var valor: String = "L"
	if bruto is Dictionary:
		valor = str((bruto as Dictionary).get("age", "L"))
	elif bruto is String or bruto is float or bruto is int:
		valor = str(bruto)
	valor = valor.strip_edges().to_upper().trim_suffix("+").trim_suffix(".0")
	if valor in ["0", "LIVRE", ""]:
		valor = "L"
	return valor if valor in IDADES else "L"


static func idade_numero(song: Dictionary) -> int:
	var valor: String = idade(song)
	return 0 if valor == "L" else int(valor)


static func descritores(song: Dictionary) -> Array[String]:
	var saida: Array[String] = []
	var bruto: Variant = song.get("rating", {})
	if bruto is Dictionary:
		var lista: Variant = (bruto as Dictionary).get("descriptors", [])
		if lista is Array:
			for item in lista as Array:
				var texto: String = str(item).strip_edges()
				if not texto.is_empty():
					saida.append(texto)
	return saida


static func cor(valor: String) -> Color:
	match valor:
		"10":
			return Color8(0, 149, 218)
		"12":
			return Color8(251, 193, 21)
		"14":
			return Color8(245, 130, 31)
		"16":
			return Color8(236, 29, 37)
		"18":
			return Color8(22, 22, 22)
		_:
			return Color8(12, 158, 73)


static func cor_do_texto(valor: String) -> Color:
	return Color(0.08, 0.06, 0.02, 1.0) if valor == "12" else Color.WHITE


static func precisa_de_aviso(song: Dictionary) -> bool:
	return idade_numero(song) >= IDADE_DE_AVISO


## "LIVRE PARA TODOS OS PÚBLICOS" / "NÃO RECOMENDADO PARA MENORES DE 16 ANOS"
static func frase(song: Dictionary) -> String:
	var numero: int = idade_numero(song)
	if numero <= 0:
		return "LIVRE PARA TODOS OS PÚBLICOS"
	return "NÃO RECOMENDADO PARA MENORES DE %d ANOS" % numero


static func frase_descritores(song: Dictionary) -> String:
	var lista: Array[String] = descritores(song)
	if lista.is_empty():
		return ""
	return " • ".join(PackedStringArray(lista)).to_upper()


## Desenha o selo quadrado (cantos arredondados) com a idade no meio.
static func desenhar_selo(
	canvas: CanvasItem,
	retangulo: Rect2,
	song: Dictionary,
	font: Font,
	alpha: float = 1.0
) -> void:
	var valor: String = idade(song)
	var fundo: Color = cor(valor)
	fundo.a = alpha
	var raio: float = retangulo.size.y * 0.20
	var caixa := StyleBoxFlat.new()
	caixa.bg_color = fundo
	caixa.set_corner_radius_all(int(raio))
	caixa.border_color = Color(1.0, 1.0, 1.0, 0.92 * alpha)
	caixa.set_border_width_all(maxi(2, int(retangulo.size.y * 0.055)))
	canvas.draw_style_box(caixa, retangulo)

	var tamanho: int = int(retangulo.size.y * (0.62 if valor == "L" else 0.52))
	var medida: Vector2 = font.get_string_size(valor, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho)
	var origem := Vector2(
		retangulo.position.x + (retangulo.size.x - medida.x) * 0.5,
		retangulo.position.y + retangulo.size.y * 0.5 + tamanho * 0.36
	)
	var tinta: Color = cor_do_texto(valor)
	tinta.a = alpha
	canvas.draw_string(font, origem, valor, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho, tinta)

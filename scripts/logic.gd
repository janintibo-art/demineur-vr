class_name Logic
extends RefCounted
## Solveur de demineur : dit si une grille peut etre finie sans jamais deviner,
## en partant de la premiere case cassee. Il raisonne comme un joueur :
##  - un chiffre qui a deja tous ses drapeaux : ses autres voisines sont sures ;
##  - un chiffre qui a autant de voisines cachees que de mines : ce sont des mines ;
##  - deux chiffres voisins compares entre eux (les voisines de l'un sont
##    incluses dans celles de l'autre) ;
##  - le nombre total de mines restantes, a la fin.


## mine : une case par entree (true = mine). start : indice de la premiere case.
## table : voisines de chaque case (PackedInt32Array) ; vide = grille plate.
static func solvable(w: int, h: int, mine: Array, start: int, table: Array = []) -> bool:
	var n := w * h
	var nb: Array = table
	if nb.is_empty():
		nb = []
		nb.resize(n)
		for i in n:
			var x := i % w
			var y := i / w
			var lst := PackedInt32Array()
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var nx := x + dx
					var ny := y + dy
					if nx >= 0 and ny >= 0 and nx < w and ny < h:
						lst.append(ny * w + nx)
			nb[i] = lst
	var adj := PackedInt32Array()
	adj.resize(n)
	var total_mines := 0
	for i in n:
		var count := 0
		for j in nb[i]:
			if mine[j]:
				count += 1
		adj[i] = count
		if mine[i]:
			total_mines += 1
	if mine[start]:
		return false

	# 0 = cachee, 1 = revelee, 2 = mine reperee
	var st := PackedByteArray()
	st.resize(n)
	var revealed := 0
	var flagged := 0
	var frontier: Array[int] = []   ## chiffres a examiner

	var stack: Array[int] = [start]
	while not stack.is_empty():
		var c: int = stack.pop_back()
		if st[c] != 0:
			continue
		if mine[c]:
			return false   # ne devrait jamais arriver : le solveur ne se trompe pas
		st[c] = 1
		revealed += 1
		if adj[c] == 0:
			for j in nb[c]:
				if st[j] == 0:
					stack.append(j)
		else:
			frontier.append(c)

	var goal := n - total_mines
	var progress := true
	while revealed < goal and progress:
		progress = false
		var to_reveal: Array[int] = []
		var active: Array[int] = []
		# Regles simples
		for c in frontier:
			var hidden := PackedInt32Array()
			var flags := 0
			for j in nb[c]:
				if st[j] == 0:
					hidden.append(j)
				elif st[j] == 2:
					flags += 1
			if hidden.is_empty():
				continue
			var left: int = adj[c] - flags
			if left == 0:
				to_reveal.append_array(hidden)
			elif left == hidden.size():
				for j in hidden:
					if st[j] == 0:
						st[j] = 2
						flagged += 1
				progress = true
			else:
				active.append(c)
		# Regle des paires : comparer deux chiffres proches
		if to_reveal.is_empty() and not progress:
			var info := {}
			for c in active:
				var hidden := {}
				var flags := 0
				for j in nb[c]:
					if st[j] == 0:
						hidden[j] = true
					elif st[j] == 2:
						flags += 1
				info[c] = [hidden, adj[c] - flags]
			for a in active:
				var ha: Dictionary = info[a][0]
				var ma: int = info[a][1]
				# chiffres proches : voisins des voisines cachees de a
				var near := {}
				for j in ha:
					for k in nb[j]:
						if k != a and info.has(k):
							near[k] = true
				for b in near:
					if true:
						var hb: Dictionary = info[b][0]
						var mb: int = info[b][1]
						# les cachees de a sont-elles toutes chez b ?
						var inside := true
						for j in ha:
							if not hb.has(j):
								inside = false
								break
						if inside:
							var diff: Array[int] = []
							for j in hb:
								if not ha.has(j):
									diff.append(j)
							if diff.is_empty():
								continue
							var md := mb - ma
							if md == 0:
								to_reveal.append_array(diff)
							elif md == diff.size():
								for j in diff:
									if st[j] == 0:
										st[j] = 2
										flagged += 1
								progress = true
						else:
							# a a plus de mines a placer que b n'en a hors de a :
							# les cachees de a hors de b sont alors toutes des mines
							var only_a: Array[int] = []
							for j in ha:
								if not hb.has(j):
									only_a.append(j)
							if ma - mb == only_a.size() and only_a.size() > 0:
								for j in only_a:
									if st[j] == 0:
										st[j] = 2
										flagged += 1
								progress = true
								# et les cachees de b hors de a sont sures
								for j in hb:
									if not ha.has(j):
										to_reveal.append(j)
					if progress or not to_reveal.is_empty():
						break
				if progress or not to_reveal.is_empty():
					break
		# Nombre total de mines
		if to_reveal.is_empty() and not progress:
			var hidden_count := n - revealed - flagged
			if total_mines - flagged == 0 or total_mines - flagged == hidden_count:
				for i in n:
					if st[i] == 0:
						if total_mines - flagged == 0:
							to_reveal.append(i)
						else:
							st[i] = 2
							flagged += 1
							progress = true
		# Reveler les cases sures trouvees
		for c0 in to_reveal:
			stack = [c0]
			while not stack.is_empty():
				var c: int = stack.pop_back()
				if st[c] != 0:
					continue
				if mine[c]:
					return false
				st[c] = 1
				revealed += 1
				progress = true
				if adj[c] == 0:
					for j in nb[c]:
						if st[j] == 0:
							stack.append(j)
				else:
					frontier.append(c)
		# Garder seulement les chiffres encore utiles
		var keep: Array[int] = []
		for c in frontier:
			for j in nb[c]:
				if st[j] == 0:
					keep.append(c)
					break
		frontier = keep
	return revealed >= goal

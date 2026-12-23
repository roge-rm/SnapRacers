class_name PieceRun
extends RefCounted

## Copying a run of a course's pieces: which pieces are in it, the course with
## the copy in, and what stops it going there. A copy is only road. The start
## line, landmarks, painted ground, hills and water stay where they are.

## The pieces of a run in driving order: piece `from` and the `span` pieces
## ahead of it, or behind it when that's negative, over the start line if it
## gets there.
static func spanning(from: int, span: int, count: int) -> Array[int]:
	var out: Array[int] = []
	for step in range(mini(span, 0), maxi(span, 0) + 1):
		out.append(posmod(from + step, count))
	return out


## The span that takes a run from piece `from` to piece `to`: the shorter way
## round on a course that closes.
static func span_to(pieces: Array, from: int, to: int, closes: bool) -> int:
	var span := to - from
	if not closes or span == 0:
		return span
	var other := other_way(span, pieces.size())
	return span if _metres(pieces, spanning(from, span, pieces.size())) <= _metres(pieces, spanning(from, other, pieces.size())) else other


## The span to the same piece going the other way round.
static func other_way(span: int, count: int) -> int:
	return span - signi(span) * count


static func _metres(pieces: Array, run: Array[int]) -> float:
	var total := 0.0
	for i in run:
		total += TrackPiece.from_spec(pieces[i]).run_length()
	return total


## Copies of the run's pieces, with all their settings.
static func specs(pieces: Array, run: Array[int]) -> Array:
	return run.map(func(i: int) -> Dictionary: return pieces[i].duplicate(true))


## The course with `added` in after piece `after`.
static func with_copy(course: CourseDesign, added: Array, after: int) -> CourseDesign:
	var out := course.duplicate_design()
	out.pieces = out.pieces.slice(0, after + 1) + added.duplicate(true) + out.pieces.slice(after + 1)
	return out


## Why `added` can't go in after piece `after`, or "". What was already wrong
## with the course doesn't stop it. `track` is the course's track as it is.
static func trouble(course: CourseDesign, track: TrackPath, added: Array, after: int) -> String:
	if course.pieces.size() + added.size() > Sharing.MOST_PIECES:
		return "A course can have up to %d pieces." % Sharing.MOST_PIECES
	var made := with_copy(course, added, after)
	var path := made.track()
	var clashes := path.clashes(5.0, true)
	if not clashes.is_empty():
		if track.clashes(5.0, true).is_empty():
			return "The road would run into itself with that there."
		# It already did somewhere, so only the copy itself has to be clear.
		var last := after + added.size()
		for clash in clashes:
			for offset: float in clash:
				var at := path.piece_of[path._index_before(offset)]
				if at > after and at <= last:
					return "The road would run into itself with that there."
	if made._below_ground(path) and not course._below_ground(track):
		return "The road would go below the ground with that there."
	if made._raised_split(path) and not course._raised_split(track):
		return "Jump splits have to be on the ground."
	var crossing := LevelCrossing.problem(path)
	return crossing if crossing != LevelCrossing.problem(track) else ""

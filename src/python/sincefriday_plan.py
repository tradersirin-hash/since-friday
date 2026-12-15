"""Which store orders can be packed from the lots on the shelf. Runs inside IRIS and in plain Python.

Orders are served in the order they were promised: committed ship date, then the day they were
placed. A whole order is packed or it waits; half a gift basket is of no use to a store. Every
pick takes the oldest lot that may still ship (first expired, first out).
"""
from collections import defaultdict


def allocate(orders, recipes, lots):
    """Work out the packing plan.

    orders:  list of (order_id, committed_day, placed_day, {product: quantity})
    recipes: {product: {part: quantity per product}}; a product without a recipe is its own part
    lots:    list of (part, lot_id, expiry_day or None, quantity), only lots that may ship

    Returns (plans, shortages):
      plans:     {order_id: {"ready": bool, "waits_for": part or None, "missing": {part: units},
                             "picks": [(part, lot_id, quantity)]}}
      shortages: {part: {"on_shelf": units, "needed": units, "waiting": [order_id, ...]}}
    """
    shelf = defaultdict(list)
    for part, lot, expiry, quantity in lots:
        if quantity > 0:
            shelf[part].append([expiry is None, expiry or 0, lot, quantity])
    for part in shelf:
        shelf[part].sort()
    on_shelf = {part: sum(row[3] for row in rows) for part, rows in shelf.items()}

    plans = {}
    needed = defaultdict(float)
    waiting = defaultdict(list)
    for order_id, _committed, _placed, products in sorted(orders, key=lambda o: (o[1], o[2], o[0])):
        parts = defaultdict(float)
        for product, quantity in products.items():
            for part, per_product in recipes.get(product, {product: 1}).items():
                parts[part] += quantity * per_product
        for part, quantity in parts.items():
            needed[part] += quantity
        missing = {}
        for part, quantity in parts.items():
            left = sum(row[3] for row in shelf[part])
            if left < quantity:
                missing[part] = quantity - left
                waiting[part].append(order_id)
        plan = {"ready": not missing, "waits_for": None, "missing": missing, "picks": []}
        if missing:
            plan["waits_for"] = max(missing, key=lambda part: (missing[part], part))
        else:
            for part in sorted(parts):
                plan["picks"] += pick(shelf[part], part, parts[part])
        plans[order_id] = plan

    shortages = {
        part: {"on_shelf": on_shelf.get(part, 0), "needed": needed[part], "waiting": waiting[part]}
        for part in waiting
    }
    return plans, shortages


def pick(rows, part, quantity):
    """Take `quantity` from the oldest lots first. `rows` is changed in place."""
    picks = []
    for row in rows:
        if quantity <= 0:
            break
        taken = min(row[3], quantity)
        if taken > 0:
            picks.append((part, row[2], taken))
            row[3] -= taken
            quantity -= taken
    return picks

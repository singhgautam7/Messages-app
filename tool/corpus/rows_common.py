GROUPS = []
def G(sender, rows, bank=None, cc="IN", name=None, sim=1, thread=False):
    GROUPS.append((sender, rows.strip().split("\n"), bank, cc, name, sim, thread))

"""Illustrative one-expedition hypotheses, NOT fitted to any game telemetry."""
from fractions import Fraction as F
from itertools import product

# S: secured choice, U: utility of an unsecured item seen AFTER an elite,
# B: marginal utility of closing the breach, W: expected cost of wear on death.
# All utilities are for the next contract, not currency.
STATES = {"empty": (1, (2, 10), 16, 0), "valuable": (5, (1, 12), 4, 7)}
P_ELITE, P_BOSS = F(4, 5), F(3, 5)

def simulate(state, policy):
    s, values, b, w = STATES[state]
    # All durations are illustrative active seconds on this paper clock only.
    # Each tuple is (probability, utility, action, decision, lost_pending, complete).
    if policy == "first_abort":
        leaves = [(1, 0, 42, 2, 0, 0)]
    elif policy == "beacon":
        leaves = [(1, s, 43, 5, 0, 0)]
    elif policy == "direct":
        leaves = [(p, s + (b if win else -w), 76, 6, 0, win)
                  for p, win in [(P_BOSS, 1), (1-P_BOSS, 0)]]
    else:
        leaves = [(1-P_ELITE, s-w, 66, 6, 0, 0)]
        for i, u in enumerate(values):
            p = P_ELITE / 2
            if not policy[i]:
                leaves.append((p, s+u, 67, 7, 0, 0))
                continue
            leaves.extend([(p*P_BOSS, s+u+b, 98, 8, 0, 1),
                           (p*(1-P_BOSS), s-w, 98, 8, 1, 0)])
    assert sum(row[0] for row in leaves) == 1
    utility, action, choice, loss, finish = (sum(row[0]*row[j] for row in leaves) for j in range(1, 6))
    return F(60)*utility/(action+choice), action, choice, loss, finish

def main():
    routes = ["first_abort","beacon","direct",*product((False,True), repeat=2)]
    for state in STATES:
        result = {str(p):simulate(state,p) for p in routes}
        for name,(rate,action,choice,loss,finish) in result.items():
            print(f"{state:8} {name:16} utility/min={float(rate):5.2f} action_s={float(action):5.1f} "
                  f"decision_s={float(choice):3.1f} loss={float(loss):.2f} clears={float(finish):.2f} "
                  f"expected_s_to_close={float((action+choice)/finish) if finish else float('inf'):.1f}")
        assert result["first_abort"][0] == result["first_abort"][4] == 0
        assert result["direct"][4] > 0 and result["direct"][0] > result["first_abort"][0]
        best = max(result, key=lambda p:result[p][0])
        print("best under these assumptions only:", best)
        if state == "empty":
            assert best == "direct"
        else:
            assert best == "(False, False)"
    # Sensitivity with the SAME equipment/expected boss value, varying only pocket value.
    # This is terminal utility at a decision, NOT utility/time over a sequence of runs.
    b,w = 8,3
    assert P_BOSS*b > (1-P_BOSS)*(1+w)   # low-value pocket: risk
    assert P_BOSS*b < (1-P_BOSS)*(12+w)  # high-value pocket: bank

if __name__ == "__main__":
    main()

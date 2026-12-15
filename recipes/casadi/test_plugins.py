"""Functional tests for the split CasADi outputs.

Usage: python test_plugins.py <output>
where <output> is one of: core, ipopt, osqp, proxqp, mumps, fatrop, uno, casadi.

Every plugin test checks that the plugin is discoverable AND that it computes
the right answer: `has_*` alone is not considered proof that a plugin works.
For `core`, it also checks that no external-solver plugin leaked into the
minimal package.
"""
import sys

import casadi as ca
import numpy as np


def check_core():
    x = ca.SX.sym("x")
    f = ca.Function("f", [x], [ca.gradient(x * x, x)])
    assert float(f(3)) == 6

    # Built-in (dependency-free or LAPACK-only) plugins stay in the core
    assert ca.has_conic("qpoases")
    assert ca.has_linsol("lapackqr")
    check_qp("qpoases")
    check_qp("qrqp")
    check_nlp_sqpmethod()


def check_qp(plugin, opts=None):
    x = ca.SX.sym("x", 2)
    qp = {"x": x, "f": (x[0] - 1) ** 2 + (x[1] - 2) ** 2, "g": x[0] + x[1]}
    solver = ca.qpsol("solver", plugin, qp, opts or {})
    sol = solver(lbg=-ca.inf, ubg=1)
    # min ||x - (1,2)||^2  s.t. x0 + x1 <= 1  ->  x* = (0, 1)
    assert np.allclose(np.array(sol["x"]).ravel(), [0.0, 1.0], atol=1e-4), sol["x"]


def check_nlp_sqpmethod():
    # sqpmethod + qrqp are built in: an NLP must be solvable with core only
    x = ca.SX.sym("x", 2)
    nlp = {"x": x, "f": x[0] ** 2 + x[1] ** 2, "g": x[0] + x[1] - 10}
    solver = ca.nlpsol("solver", "sqpmethod", nlp,
                       {"qpsol": "qrqp", "print_time": False,
                        "qpsol_options": {"print_iter": False}, "print_iteration": False})
    sol = solver(lbg=0)
    assert np.allclose(np.array(sol["x"]).ravel(), [5, 5], atol=1e-6)


def hs015():
    """Hock-Schittkowski 15 (nonconvex), optimum f* = 306.5 at (0.5, 2)."""
    x = ca.SX.sym("x", 2)
    f = 100 * (x[1] - x[0] ** 2) ** 2 + (1 - x[0]) ** 2
    g = ca.vertcat(x[0] * x[1], x[0] + x[1] ** 2)
    return {"x": x, "f": f, "g": g}, dict(x0=[-2, 1], lbx=[-ca.inf, -ca.inf], ubx=[0.5, ca.inf],
                                          lbg=[1, 0], ubg=[ca.inf, ca.inf])


def check_nlp(plugin, opts):
    nlp, args = hs015()
    solver = ca.nlpsol("solver", plugin, nlp, dict(print_time=False, **opts))
    sol = solver(**args)
    assert solver.stats()["success"], solver.stats()["return_status"]
    assert abs(float(sol["f"]) - 306.5) < 1e-6 * 306.5, sol["f"]
    assert np.allclose(np.array(sol["x"]).ravel(), [0.5, 2.0], atol=1e-4), sol["x"]


def check_ipopt():
    assert ca.has_nlpsol("ipopt")
    check_nlp("ipopt", {"ipopt.print_level": 0})


def check_osqp():
    assert ca.has_conic("osqp")
    check_qp("osqp", {"osqp": {"eps_abs": 1e-9, "eps_rel": 1e-9, "verbose": False}})


def check_proxqp():
    assert ca.has_conic("proxqp")
    check_qp("proxqp", {"proxqp": {"eps_abs": 1e-9, "eps_rel": 0.0}})


def check_mumps():
    assert ca.has_linsol("mumps")
    A = ca.DM([[4, 1, 0], [1, 3, 1], [0, 1, 2]])
    b = ca.DM([1, 2, 3])
    sol = ca.solve(A, b, "mumps")
    assert np.allclose(np.array(A @ sol).ravel(), [1, 2, 3])


def check_fatrop():
    assert ca.has_nlpsol("fatrop")
    x = ca.SX.sym("x", 2)
    solver = ca.nlpsol("solver", "fatrop", {"x": x, "f": ca.sumsqr(x - 10), "g": x[0] + x[1]},
                       {"fatrop.print_level": 0, "print_time": False})
    sol = solver(lbg=-ca.inf, ubg=1)
    # min ||x - (10,10)||^2 s.t. x0 + x1 <= 1  ->  x* = (0.5, 0.5)
    assert np.allclose(np.array(sol["x"]).ravel(), [0.5, 0.5], atol=1e-6), sol["x"]


def check_uno():
    assert ca.has_nlpsol("uno")
    tol = {"primal_tolerance": 1e-8, "dual_tolerance": 1e-8}
    # Interior point with MUMPS
    check_nlp("uno", {"uno": dict(preset="ipopt", **tol)})
    # SLP with HiGHS as LP solver
    check_nlp("uno", {"uno": dict(preset="filterslp", **tol)})
    # filtersqp/funnelsqp need BQPD (not on conda-forge) for nonconvex QP
    # subproblems: HiGHS refuses them. They are intentionally not tested.


def assert_absent(kind, names):
    has = {"nlpsol": ca.has_nlpsol, "conic": ca.has_conic, "linsol": ca.has_linsol}[kind]
    for n in names:
        assert not has(n), f"{kind} plugin '{n}' unexpectedly available"


def main(target):
    if target == "core":
        check_core()
        # No external solver plugin may be in the minimal package
        assert_absent("nlpsol", ["ipopt", "fatrop", "uno"])
        assert_absent("conic", ["osqp", "proxqp", "fatrop"])
        assert_absent("linsol", ["mumps"])
    elif target == "casadi":
        # Compatibility aggregate: same solvers as the 3.7.x single package
        check_core()
        check_ipopt()
        check_osqp()
        check_proxqp()
        check_mumps()
        if sys.platform != "win32":
            check_fatrop()
        # Uno is opt-in (install casadi-uno)
        assert_absent("nlpsol", ["uno"])
    else:
        globals()["check_" + target]()
    print(f"casadi {ca.__version__}: '{target}' OK")


if __name__ == "__main__":
    main(sys.argv[1])

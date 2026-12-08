/* Functional test for the libuno C API: solve Hock-Schittkowski problem 15
 * with exact derivatives and the preset given on the command line.
 *
 *   min  100 (x1 - x0^2)^2 + (1 - x0)^2
 *   s.t. x0 x1 >= 1,  x0 + x1^2 >= 0,  x0 <= 0.5
 *
 * Known optimum: x* = (0.5, 2), f* = 306.5.
 * Usage: test_uno_c <preset>   (e.g. ipopt, filtersqp)
 */
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include "uno/Uno_C_API.h"

static uno_int f(uno_int n, const double* x, double* fx, void* u) {
   (void)n; (void)u;
   *fx = 100. * pow(x[1] - x[0] * x[0], 2.) + pow(1. - x[0], 2.);
   return 0;
}

static uno_int g(uno_int n, uno_int m, const double* x, double* gx, void* u) {
   (void)n; (void)m; (void)u;
   gx[0] = x[0] * x[1];
   gx[1] = x[0] + x[1] * x[1];
   return 0;
}

static uno_int grad_f(uno_int n, const double* x, double* df, void* u) {
   (void)n; (void)u;
   df[0] = 400. * pow(x[0], 3.) - 400. * x[0] * x[1] + 2. * x[0] - 2.;
   df[1] = 200. * (x[1] - x[0] * x[0]);
   return 0;
}

/* Jacobian in COO format: (0,0) (1,0) (0,1) (1,1) */
static uno_int jac_g(uno_int n, uno_int nnz, const double* x, double* v, void* u) {
   (void)n; (void)nnz; (void)u;
   v[0] = x[1];
   v[1] = 1.;
   v[2] = x[0];
   v[3] = 2. * x[1];
   return 0;
}

/* Lower triangle of the Lagrangian Hessian: (0,0) (1,0) (1,1), negative multiplier convention */
static uno_int hess_l(uno_int n, uno_int m, uno_int nnz, const double* x, double sigma,
      const double* y, double* v, void* u) {
   (void)n; (void)m; (void)nnz; (void)u;
   v[0] = sigma * (1200. * x[0] * x[0] - 400. * x[1] + 2.);
   v[1] = -400. * sigma * x[0] - y[0];
   v[2] = 200. * sigma - 2. * y[1];
   return 0;
}

int main(int argc, char** argv) {
   const char* preset = argc > 1 ? argv[1] : "ipopt";
   uno_int major, minor, patch;
   uno_get_version(&major, &minor, &patch);
   printf("Uno v%d.%d.%d, preset %s\n", (int)major, (int)minor, (int)patch, preset);

   double xl[] = {-INFINITY, -INFINITY};
   double xu[] = {0.5, INFINITY};
   double gl[] = {1., 0.};
   double gu[] = {INFINITY, INFINITY};
   uno_int jrow[] = {0, 1, 0, 1};
   uno_int jcol[] = {0, 0, 1, 1};
   uno_int hrow[] = {0, 1, 1};
   uno_int hcol[] = {0, 0, 1};
   double x0[] = {-2., 1.};

   void* model = uno_create_model(UNO_PROBLEM_NONLINEAR, 2, xl, xu, UNO_ZERO_BASED_INDEXING);
   uno_set_objective(model, UNO_MINIMIZE, f, grad_f);
   uno_set_constraints(model, 2, g, gl, gu, 4, jrow, jcol, jac_g);
   uno_set_lagrangian_hessian(model, 3, UNO_LOWER_TRIANGLE, hrow, hcol, hess_l);
   uno_set_lagrangian_sign_convention(model, UNO_MULTIPLIER_NEGATIVE);
   uno_set_initial_primal_iterate(model, x0);

   void* solver = uno_create_solver();
   uno_set_solver_preset(solver, preset);
   uno_optimize(solver, model);

   const uno_int opt_status = uno_get_optimization_status(solver);
   const uno_int sol_status = uno_get_solution_status(solver);
   const double obj = uno_get_solution_objective(solver);
   double x[2];
   uno_get_primal_solution(solver, x);
   printf("method: %s\nstatus %d/%d, f = %.10g, x = (%.10g, %.10g)\n",
      uno_get_method_description(solver), (int)opt_status, (int)sol_status, obj, x[0], x[1]);

   int ok = opt_status == UNO_SUCCESS && sol_status == UNO_FEASIBLE_KKT_POINT &&
      fabs(obj - 306.5) < 1e-6 * 306.5 && fabs(x[0] - 0.5) < 1e-4 && fabs(x[1] - 2.) < 1e-4;

   uno_destroy_solver(solver);
   uno_destroy_model(model);
   if (!ok) {
      fprintf(stderr, "FAILED: unexpected solution\n");
      return EXIT_FAILURE;
   }
   printf("OK\n");
   return EXIT_SUCCESS;
}

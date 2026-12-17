// A C++ application that uses the C++ SDK, and embeds Python with the Python SDK
#include <Python.h>
#include <string>
extern "C" int cpp_side();
int main(int argc, char** argv) {
  Py_Initialize();
  PyRun_SimpleString("import sys; sys.path.insert(0, '.')");
  for (char c : std::string(argv[1]))
    if (c == 'c') { if (cpp_side()) return 1; }
    else if (PyRun_SimpleString("import py_side; py_side.py_side()")) return 1;
  return 0;
}

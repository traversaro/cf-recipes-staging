#include <cstdio>
int main() { try { throw 42; } catch (int i) { std::printf("caught %d\n", i); } }

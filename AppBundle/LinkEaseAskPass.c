#include <stdio.h>
#include <stdlib.h>

int main(void) {
    const char *password = getenv("LINKEASE_SSH_PASSWORD");
    if (password != NULL) {
        fputs(password, stdout);
    }
    fputc('\n', stdout);
    return 0;
}

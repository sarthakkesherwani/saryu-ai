#ifdef __cplusplus
extern "C" {
#endif
int start_model(const char *);
const char *system_prompt(void);
int token_count(const char *);
void stop_reply(void);
void reset_stop(void);
void release_model(void);
int answer(const char *, void (*emit)(const char *, int));
#ifdef __cplusplus
}
#endif

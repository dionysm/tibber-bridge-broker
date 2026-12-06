FROM eclipse-mosquitto:2
# Minimal anonymous TLS listener; config and certs are read at runtime.
COPY run.sh /run.sh
RUN chmod +x /run.sh
ENTRYPOINT []
CMD ["/run.sh"]

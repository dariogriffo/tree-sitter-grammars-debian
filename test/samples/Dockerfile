FROM debian:trixie AS build
ARG VERSION=1
RUN apt-get update && apt-get install -y gcc
COPY . /src
WORKDIR /src
ENV LANG=C.UTF-8
CMD ["/src/run"]

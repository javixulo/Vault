# syntax=docker/dockerfile:1
# The build stage always runs on the machine that builds (the output is the same for every architecture: portable
# assemblies), so a multi-platform build does not compile under emulation.
FROM --platform=$BUILDPLATFORM mcr.microsoft.com/dotnet/sdk:11.0 AS build
# The version comes from the release tag (release workflow); any other build says it is a development build.
ARG VERSION=0.0.0-dev
WORKDIR /src
COPY global.json Directory.Build.props Directory.Packages.props ./
COPY src/Vault.Core/Vault.Core.csproj src/Vault.Core/
COPY src/Vault.Mcp/Vault.Mcp.csproj src/Vault.Mcp/
RUN dotnet restore src/Vault.Mcp
COPY src/ src/
RUN dotnet publish src/Vault.Mcp -c Release --no-restore -p:Version=${VERSION} -o /app

FROM mcr.microsoft.com/dotnet/aspnet:11.0
ARG VERSION=0.0.0-dev
LABEL org.opencontainers.image.title="Vault" \
      org.opencontainers.image.description="Read-only MCP server for the OpenMediaVault API" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.version="${VERSION}"
# curl is only for the HEALTHCHECK: the runtime image has no HTTP client.
RUN apt-get update && apt-get install -y --no-install-recommends curl && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /app .

# Vault keeps nothing: there is no data folder and no volume. The OMV password is a Docker secret, a file that docker
# compose mounts at /run/secrets/omv_password (see docker-compose.yml). The folder exists so the file can also be
# copied in by the tests. The OMV address and user are not in the image: set Vault__OmvBaseUrl and Vault__OmvUsername.
RUN mkdir -p /run/secrets
ENV ASPNETCORE_HTTP_PORTS=8080 \
    Vault__OmvPasswordFile=/run/secrets/omv_password

EXPOSE 8080
# Every 5 seconds while it starts (--start-interval needs Docker Engine 25 or later), then every 5 minutes.
HEALTHCHECK --interval=5m --timeout=5s --start-period=20s --start-interval=5s --retries=3 \
  CMD curl -fs http://localhost:8080/health || exit 1
ENTRYPOINT ["dotnet", "Vault.Mcp.dll"]

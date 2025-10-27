# Keycloak

Keycloak runs within `Docker` that is used for application development.

## Assumption

* You are running within the `docker` network `nginx-proxy`.

## Configuration

Make a copy of `.env.example`, and name it `.env`. Update the configuration accordingly.

## Setup

Build the Keycloak container, and start an instance.

    docker-compose up -d

You can then access the WebUI through the following URL:

    http://127.0.0.1:8080

## Using the Admin API

Refer to [sample.sh](sample.sh) on how to create realm, groups, client, roles and users

Refer to [route.http](route.http) on how to interact wit the Admin API.

## Endpoint Configuration URL

Assuming that `my-realm` is the new realm, the OpenID Endpoint Configuration URL should look like this.

    # Example
    http://127.0.0.1:8080/realms/my-realm/.well-known/openid-configuration

## Relationship

```mermaid
graph LR
    client(Client)
    group(Group)
    realm(Realm)
    role(Role)
    user(User)

    realm -- contains --> group
    realm -- contains --> user
    realm -- contains --> client
    user -- member of --> group
    user -- assigned --> role
    client -- assigned --> role
    group -- assigned --> role
```

## Theme

**NOTE** Apply theme to your realm only. NOT the main realm.

To use our theme, navigate to your realm, then `Realm settings` > `Themes`, under `Login theme`, choose `my-challenge-theme`.

The theme `themes/my-challenge-theme.jar` was generated using the code found in `keycloakify/src`.

## Keycloakify

Using Angular, here's a suggested configuration.

```
// vite.config.ts

  ...
  ...
  plugins: [
    angular(),
    keycloakify({
      accountThemeImplementation: 'none',
      keycloakVersionTargets: {
        "22-to-25": false,
        "all-other-versions": "my-challenge-theme.jar",
      },
      themeName: "my-challenge-theme",
    }),
  ],
  ...
  ...
```

### Favicon

In keycloakify, replace `public/favicon-32x32.png` with your own favicon.

## Reference

* [Get started with Keycloak on Docker](https://www.keycloak.org/getting-started/getting-started-docker)
* [Keycloak theming](https://github.com/keycloakify/keycloakify)

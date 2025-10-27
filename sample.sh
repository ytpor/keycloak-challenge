#!/bin/bash
# Sample script that will create realm, groups, client, roles and users

jq_not_installed() { echo "jq not installed" 1>&2; exit 1; }

not_found() { local COMMENT="$1"; echo "${COMMENT} not found" 1>&2; exit 1; }

if ! command -v jq &> /dev/null; then
    jq_not_installed
fi

# Load environment variables from .env file
if [ -f .env ]; then
  export $(grep -v '^#' .env | xargs)
else
    not_found ".env"
fi

HOST=http://localhost:${KEYCLOAK_PORT}
REALM=${KC_REALM}
GROUP_ADMIN="Administrator"
GROUP_VIEWER="Viewer"
ROLE_ADMIN="admin"
ROLE_USER="user"
ROLES_CATEGORY=("can-create-category" "can-view-category" "can-edit-category" "can-delete-category")
ROLE_CATEGORY_ADMIN="category-manager"
ROLE_CATEGORY_VIEWER="category-viewer"
ROLES_ATTRIBUTE=("can-create-attribute" "can-view-attribute" "can-edit-attribute" "can-delete-attribute")
ROLE_ATTRIBUTE_ADMIN="attribute-manager"
ROLE_ATTRIBUTE_VIEWER="attribute-viewer"
ROLES_MESSAGE=("can-send-attribute-message" "can-send-category-message")
ROLE_MESSAGE_ADMIN="message-manager"
ROLE_MESSAGE_VIEWER="message-viewer"
ROLES_WEATHER=("can-view-weather")
ROLE_WEATHER_ADMIN="weather-manager"
ROLE_WEATHER_VIEWER="weather-viewer"

get_access_token() {
    local RESPONSE

    RESPONSE=$(curl -s \
        -X POST "${HOST}/realms/master/protocol/openid-connect/token" \
        -H "Content-Type: application/x-www-form-urlencoded" \
        -d "grant_type=password" \
        -d "client_id=admin-cli" \
        -d "username=${KEYCLOAK_ADMIN}" \
        -d "password=${KEYCLOAK_ADMIN_PWD}")

    # Extract access_token using jq
    ACCESS_TOKEN=$(echo "${RESPONSE}" | jq -r .access_token)
}

check_access_token() {
    if [[ "${ACCESS_TOKEN}" == "null" || -z "${ACCESS_TOKEN}" ]]; then
        not_found "access_token"
    fi
}

check_status_code() {
    local COMMENT="$1"
    local STATUS_CODE="$2"

    if [[ "${STATUS_CODE}" == "201" ]]; then
        echo "✅ ${COMMENT} created successfully."
    elif [[ "${STATUS_CODE}" == "409" ]]; then
        echo "📌 ${COMMENT} already exists."
    else
        echo "❌ Failed to create ${COMMENT}. HTTP status: ${STATUS_CODE}"
        exit 1
    fi
}

create_realm() {
    local STATUS_CODE

    STATUS_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X POST "${HOST}/admin/realms" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
                \"realm\": \"${REALM}\",
                \"enabled\": true
            }")

    check_status_code "Realm '${REALM}'" ${STATUS_CODE}

    curl -s -X PUT "${HOST}/admin/realms/${REALM}" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"registrationAllowed\": true,
            \"loginWithEmailAllowed\": true,
            \"verifyEmail\": false,
            \"rememberMe\": true
        }"
}

create_frontend_client() {
    local CLIENT_FRONTEND="$1"
    local CLIENT_FRONTEND_REDIRECT="$2"
    local CLIENT_FRONTEND_ORIGIN="$3"

    local STATUS_CODE

    STATUS_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X POST "${HOST}/admin/realms/${REALM}/clients" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"clientId\": \"${CLIENT_FRONTEND}\",
            \"name\": \"My Angular Client\",
            \"protocol\": \"openid-connect\",
            \"publicClient\": true,
            \"redirectUris\": [\"${CLIENT_FRONTEND_REDIRECT}\"],
            \"webOrigins\": [\"${CLIENT_FRONTEND_ORIGIN}\"],
            \"standardFlowEnabled\": true,
            \"implicitFlowEnabled\": false,
            \"directAccessGrantsEnabled\": false,
            \"serviceAccountsEnabled\": false,
            \"enabled\": true
        }")

    check_status_code "Client '${CLIENT_FRONTEND}'" ${STATUS_CODE}
}

create_flutter_client() {
    local CLIENT_FLUTTER="$1"
    local CLIENT_FLUTTER_REDIRECT="$2"
    local STATUS_CODE

    STATUS_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X POST "${HOST}/admin/realms/${REALM}/clients" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"clientId\": \"${CLIENT_FLUTTER}\",
            \"name\": \"My Flutter Client - ${CLIENT_FLUTTER}\",
            \"protocol\": \"openid-connect\",
            \"publicClient\": true,
            \"redirectUris\": [\"${CLIENT_FLUTTER_REDIRECT}\"],
            \"webOrigins\": [],
            \"standardFlowEnabled\": true,
            \"implicitFlowEnabled\": false,
            \"directAccessGrantsEnabled\": true,
            \"serviceAccountsEnabled\": false,
            \"enabled\": true
        }")

    check_status_code "Client '${CLIENT_FLUTTER}'" ${STATUS_CODE}
}

get_apisix_client_secret() {
    local SECRET

    SECRET=$(curl -s -X GET \
        "${HOST}/admin/realms/${REALM}/clients?clientId=${KC_CLIENT_GATEWAY}" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" | jq -r '.[0].secret')

    if [[ "${SECRET}" ]]; then
        echo "🗝️ Client '${KC_CLIENT_GATEWAY}' Secret: ${SECRET}"
    fi
}

create_gateway_client() {
    local CLIENT_GATEWAY=$1
    local STATUS_CODE

    STATUS_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X POST "${HOST}/admin/realms/${REALM}/clients" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"clientId\": \"${CLIENT_GATEWAY}\",
            \"name\": \"My APISIX Client\",
            \"protocol\": \"openid-connect\",
            \"publicClient\": false,
            \"standardFlowEnabled\": false,
            \"implicitFlowEnabled\": false,
            \"directAccessGrantsEnabled\": false,
            \"serviceAccountsEnabled\": true,
            \"clientAuthenticatorType\": \"client-secret\",
            \"enabled\": true,
            \"bearerOnly\": true
        }")

    check_status_code "Client '${CLIENT_GATEWAY}'" ${STATUS_CODE}
}

create_development_client() {
    local CLIENT_DEVELOPMENT=$1
    local STATUS_CODE

    STATUS_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X POST "${HOST}/admin/realms/${REALM}/clients" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"clientId\": \"${CLIENT_DEVELOPMENT}\",
            \"name\": \"My Springboot Client\",
            \"protocol\": \"openid-connect\",
            \"publicClient\": false,
            \"standardFlowEnabled\": false,
            \"implicitFlowEnabled\": false,
            \"directAccessGrantsEnabled\": true,
            \"serviceAccountsEnabled\": true,
            \"clientAuthenticatorType\": \"client-secret\",
            \"attributes\": {
            \"access.token.signed.response.alg\": \"RS256\",
            \"id.token.signed.response.alg\": \"RS256\"
            },
            \"enabled\": true,
            \"bearerOnly\": false
        }")

    check_status_code "Client '${CLIENT_DEVELOPMENT}'" ${STATUS_CODE}
}

get_springboot_client_uuid() {
    CLIENT_UUID=$(curl -s -X GET "${HOST}/admin/realms/${REALM}/clients?clientId=${KC_CLIENT_BACKEND}" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" | jq -r '.[0].id')

    if [[ -z "${CLIENT_UUID}" || "${CLIENT_UUID}" == "null" ]]; then
        not_found "Client '${KC_CLIENT_BACKEND}'"
    fi
}

create_role() {
    local ROLE=$1
    local STATUS_CODE

    STATUS_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X POST "${HOST}/admin/realms/${REALM}/roles" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"name\": \"${ROLE}\"
        }")

    check_status_code "Role '${ROLE}'" ${STATUS_CODE}
}

create_roles() {
    local ROLES=("$@")
    local ROLE
    local STATUS_CODE

    for ROLE in "${ROLES[@]}"; do
        STATUS_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
            -X POST "${HOST}/admin/realms/${REALM}/roles" \
            -H "Authorization: Bearer ${ACCESS_TOKEN}" \
            -H "Content-Type: application/json" \
            -d "{
                \"name\": \"${ROLE}\"
            }")

        check_status_code "Role '${ROLE}'" ${STATUS_CODE}
    done
}

get_role() {
    local ROLE_NAME="$1"

    ROLE_RESPONSE=$(curl -s \
        -X GET "${HOST}/admin/realms/${REALM}/roles/${ROLE_NAME}" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}")

    if [[ -z "${ROLE_RESPONSE}" || "${ROLE_RESPONSE}" == "null" ]]; then
        not_found "Role '${ROLE_NAME}'"
    fi
}

get_category_roles() {
    local RESPONSE

    RESPONSE=$(curl -s -X GET "${HOST}/admin/realms/${REALM}/roles" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}")

    CATEGORY_CREATE_ROLE=$(echo "${RESPONSE}" | jq '.[] | select(.name=="can-create-category")')
    CATEGORY_VIEW_ROLE=$(echo "${RESPONSE}" | jq '.[] | select(.name=="can-view-category")')
    CATEGORY_EDIT_ROLE=$(echo "${RESPONSE}" | jq '.[] | select(.name=="can-edit-category")')
    CATEGORY_DELETE_ROLE=$(echo "${RESPONSE}" | jq '.[] | select(.name=="can-delete-category")')
}

get_attribute_roles() {
    local RESPONSE

    RESPONSE=$(curl -s -X GET "${HOST}/admin/realms/${REALM}/roles" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}")

    ATTRIBUTE_CREATE_ROLE=$(echo "${RESPONSE}" | jq '.[] | select(.name=="can-create-attribute")')
    ATTRIBUTE_VIEW_ROLE=$(echo "${RESPONSE}" | jq '.[] | select(.name=="can-view-attribute")')
    ATTRIBUTE_EDIT_ROLE=$(echo "${RESPONSE}" | jq '.[] | select(.name=="can-edit-attribute")')
    ATTRIBUTE_DELETE_ROLE=$(echo "${RESPONSE}" | jq '.[] | select(.name=="can-delete-attribute")')
}

get_message_roles() {
    local RESPONSE

    RESPONSE=$(curl -s -X GET "${HOST}/admin/realms/${REALM}/roles" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}")

    MESSAGE_SEND_ATTRIBUTE_ROLE=$(echo "${RESPONSE}" | jq '.[] | select(.name=="can-send-attribute-message")')
    MESSAGE_SEND_CATEGORY_ROLE=$(echo "${RESPONSE}" | jq '.[] | select(.name=="can-send-category-message")')
}


get_weather_roles() {
    local RESPONSE

    RESPONSE=$(curl -s -X GET "${HOST}/admin/realms/${REALM}/roles" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}")

    WEATHER_VIEW_ROLE=$(echo "${RESPONSE}" | jq '.[] | select(.name=="can-view-weather")')
}

create_composite_role() {
    local ROLE_NAME="$1"
    local ROLES="$2"
    local STATUS_CODE

    STATUS_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X POST "${HOST}/admin/realms/${REALM}/roles" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{\"name\": \"${ROLE_NAME}\", \"composite\": true}")

    check_status_code "Composite role '${ROLE_NAME}'" ${STATUS_CODE}

    curl -s -X POST "${HOST}/admin/realms/${REALM}/roles/${ROLE_NAME}/composites" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "[${ROLES}]"

    echo "📌 Roles assigned to composite role '${ROLE_NAME}'."
}

get_group_uuid() {
    local GROUP_NAME="$1"

    GROUP_UUID=$(curl -s -X GET "${HOST}/admin/realms/${REALM}/groups?search=${GROUP_NAME}" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" | jq -r '.[0].id')

    if [[ -z "${GROUP_UUID}" || "${GROUP_UUID}" == "null" ]]; then
        not_found "Group '${GROUP_NAME}'"
    fi
}

create_group() {
    local GROUP_NAME="$1"
    local STATUS_CODE

    STATUS_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X POST "${HOST}/admin/realms/${REALM}/groups" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{\"name\": \"${GROUP_NAME}\"}")

    check_status_code "Group '${GROUP_NAME}'" ${STATUS_CODE}
}

get_user_uuid() {
    local USERNAME="$1"

    USER_UUID=$(curl -s -X GET "${HOST}/admin/realms/${REALM}/users?username=${USERNAME}" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" | jq -r '.[0].id')

    if [[ -z "${USER_UUID}" || "${USER_UUID}" == "null" ]]; then
        not_found "User '${USERNAME}'"
    fi
}

create_user() {
    local USERNAME="$1"
    local PASSWORD="$2"
    local LASTNAME="$3"
    local STATUS_CODE

    STATUS_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X POST "${HOST}/admin/realms/${REALM}/users" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"username\": \"${USERNAME}\",
            \"email\": \"${USERNAME}\",
            \"firstName\": \"Test\",
            \"lastName\": \"${LASTNAME}\",
            \"enabled\": true,
            \"emailVerified\": true,
            \"credentials\": [{
                \"type\": \"password\",
                \"value\": \"${PASSWORD}\",
                \"temporary\": false
            }]
        }")

    check_status_code "User '${USERNAME}'" ${STATUS_CODE}
}

add_role_to_group() {
    local GROUP_NAME="$1"
    local ROLE_NAME="$2"
    local STATUS_CODE

    get_group_uuid ${GROUP_NAME}
    get_role ${ROLE_NAME}

    STATUS_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X POST "${HOST}/admin/realms/${REALM}/groups/${GROUP_UUID}/role-mappings/realm" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "[${ROLE_RESPONSE}]")

    if [[ "${STATUS_CODE}" == "204" ]]; then
        echo "📌 Role '${ROLE_NAME}' assigned to group '${GROUP_NAME}' successfully."
    else
        echo "❌ Failed to assign role '${ROLE_NAME}' to group '${GROUP_NAME}'. HTTP status: ${STATUS_CODE}"
    fi
}

set_default_group() {
    local GROUP_NAME="$1"
    local STATUS_CODE

    get_group_uuid ${GROUP_NAME}

    STATUS_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X PUT "${HOST}/admin/realms/${REALM}/default-groups/${GROUP_UUID}" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}")

    if [[ "${STATUS_CODE}" == "204" ]]; then
        echo "⚙️ Group '${GROUP_NAME}' set as default group for realm '${REALM}'."
    else
        echo "❌ Failed to set default group. HTTP status: ${STATUS_CODE}"
    fi
}

add_user_to_group() {
    local USERNAME="$1"
    local GROUP_NAME="$2"
    local STATUS_CODE

    get_user_uuid ${USERNAME}
    get_group_uuid ${GROUP_NAME}

    STATUS_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X PUT "${HOST}/admin/realms/${REALM}/users/${USER_UUID}/groups/${GROUP_UUID}" \
        -H "Authorization: Bearer ${ACCESS_TOKEN}")

    if [[ "${STATUS_CODE}" == "204" ]]; then
        echo "📌 User '${USERNAME}' added to group '${GROUP_NAME}' successfully."
    else
        echo "❌ Failed to add user '${USERNAME}' to group '${GROUP_NAME}'. HTTP status: ${STATUS_CODE}"
    fi
}

main() {
    get_access_token
    check_access_token
    create_realm
    create_group ${GROUP_ADMIN}
    create_group ${GROUP_VIEWER}
    set_default_group ${GROUP_VIEWER}
    create_frontend_client ${KC_CLIENT_FRONTEND} ${KC_CLIENT_FRONTEND_REDIRECT} ${KC_CLIENT_FRONTEND_ORIGIN}
    create_flutter_client ${KC_CLIENT_MOBILE} ${KC_CLIENT_MOBILE_REDIRECT}
    create_flutter_client ${KC_CLIENT_BROWSER} ${KC_CLIENT_BROWSER_REDIRECT}
    create_gateway_client ${KC_CLIENT_GATEWAY}
    get_apisix_client_secret
    # used for development
    create_development_client ${KC_CLIENT_BACKEND}
    get_springboot_client_uuid
    # category
    create_roles ${ROLES_CATEGORY[@]}
    get_category_roles
    create_composite_role ${ROLE_CATEGORY_ADMIN} "${CATEGORY_CREATE_ROLE}, ${CATEGORY_VIEW_ROLE}, ${CATEGORY_EDIT_ROLE}, ${CATEGORY_DELETE_ROLE}"
    create_composite_role ${ROLE_CATEGORY_VIEWER} "${CATEGORY_VIEW_ROLE}"
    add_role_to_group ${GROUP_ADMIN} ${ROLE_CATEGORY_ADMIN}
    add_role_to_group ${GROUP_VIEWER} ${ROLE_CATEGORY_VIEWER}
    # attribute
    create_roles ${ROLES_ATTRIBUTE[@]}
    get_attribute_roles
    create_composite_role ${ROLE_ATTRIBUTE_ADMIN} "${ATTRIBUTE_CREATE_ROLE}, ${ATTRIBUTE_VIEW_ROLE}, ${ATTRIBUTE_EDIT_ROLE}, ${ATTRIBUTE_DELETE_ROLE}"
    create_composite_role ${ROLE_ATTRIBUTE_VIEWER} "${ATTRIBUTE_VIEW_ROLE}"
    add_role_to_group ${GROUP_ADMIN} ${ROLE_ATTRIBUTE_ADMIN}
    add_role_to_group ${GROUP_VIEWER} ${ROLE_ATTRIBUTE_VIEWER}
    # message
    create_roles ${ROLES_MESSAGE[@]}
    get_message_roles
    create_composite_role ${ROLE_MESSAGE_ADMIN} "${MESSAGE_SEND_ATTRIBUTE_ROLE}, ${MESSAGE_SEND_CATEGORY_ROLE}"
    add_role_to_group ${GROUP_ADMIN} ${ROLE_MESSAGE_ADMIN}
    # weather
    create_roles ${ROLES_WEATHER[@]}
    get_weather_roles
    create_composite_role ${ROLE_WEATHER_ADMIN} "${WEATHER_VIEW_ROLE}"
    create_composite_role ${ROLE_WEATHER_VIEWER} "${WEATHER_VIEW_ROLE}"
    add_role_to_group ${GROUP_ADMIN} ${ROLE_WEATHER_ADMIN}
    add_role_to_group ${GROUP_VIEWER} ${ROLE_WEATHER_VIEWER}
    # admin user
    create_roles ${ROLE_ADMIN}
    create_roles ${ROLE_USER}
    add_role_to_group ${GROUP_ADMIN} ${ROLE_ADMIN}
    add_role_to_group ${GROUP_VIEWER} ${ROLE_USER}
    # user
    create_user ${KC_TEST_ADMIN} ${KC_TEST_ADMIN_PWD} "Admin"
    create_user ${KC_TEST_USER} ${KC_TEST_USER_PWD} "User"
    add_user_to_group ${KC_TEST_ADMIN} ${GROUP_ADMIN}
}

# Run the script
main

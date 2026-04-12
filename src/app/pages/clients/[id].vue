<template>
  <main v-if="data">
    <Panel>
      <PanelHead>
        <PanelHeadTitle>
          {{ data.name }}
        </PanelHeadTitle>
      </PanelHead>
      <PanelBody>
        <FormElement @submit.prevent="submit">
          <FormGroup>
            <FormHeading>
              {{ $t('form.sectionGeneral') }}
            </FormHeading>
            <FormTextField
              id="name"
              v-model="data.name"
              :label="$t('general.name')"
            />
            <FormSwitchField
              id="enabled"
              v-model="data.enabled"
              :label="$t('client.enabled')"
            />
            <div class="col-span-2 flex flex-col gap-2">
              <div class="flex items-center">
                <FormLabel for="expiryMode">
                  {{ $t('client.expireDate') }}
                </FormLabel>
                <BaseTooltip :text="$t('client.expireDateDesc')">
                  <IconsInfo class="size-4" />
                </BaseTooltip>
              </div>

              <div
                id="expiryMode"
                class="flex rounded-lg border border-gray-200 p-1 dark:border-neutral-600"
              >
                <button
                  type="button"
                  class="flex-1 rounded px-2 py-1 text-xs transition"
                  :class="
                    expiryMode === 'days'
                      ? 'bg-red-800 text-white'
                      : 'text-gray-600 hover:bg-gray-100 dark:text-neutral-300 dark:hover:bg-neutral-700'
                  "
                  @click="expiryMode = 'days'"
                >
                  Days
                </button>
                <button
                  type="button"
                  class="flex-1 rounded px-2 py-1 text-xs transition"
                  :class="
                    expiryMode === 'date'
                      ? 'bg-red-800 text-white'
                      : 'text-gray-600 hover:bg-gray-100 dark:text-neutral-300 dark:hover:bg-neutral-700'
                  "
                  @click="expiryMode = 'date'"
                >
                  Date
                </button>
                <button
                  type="button"
                  class="flex-1 rounded px-2 py-1 text-xs transition"
                  :class="
                    expiryMode === 'never'
                      ? 'bg-red-800 text-white'
                      : 'text-gray-600 hover:bg-gray-100 dark:text-neutral-300 dark:hover:bg-neutral-700'
                  "
                  @click="expiryMode = 'never'"
                >
                  {{ $t('client.permanent') }}
                </button>
              </div>

              <div v-if="expiryMode === 'days'" class="flex flex-col gap-2">
                <FormNumberField
                  id="expiresInDays"
                  v-model="expiresInDays"
                  label="Days"
                />
                <p class="text-xs text-gray-500 dark:text-neutral-400">
                  Expires on: {{ daysPreviewDate }}
                </p>
              </div>

              <FormDateField
                v-if="expiryMode === 'date'"
                id="expiresAt"
                v-model="expiresAtDate"
                :label="$t('client.expireDate')"
              />
            </div>
          </FormGroup>
          <FormGroup>
            <FormHeading>{{ $t('client.address') }}</FormHeading>
            <FormTextField
              id="ipv4Address"
              v-model="data.ipv4Address"
              label="IPv4"
            />
            <FormTextField
              id="ipv6Address"
              v-model="data.ipv6Address"
              label="IPv6"
            />
            <FormInfoField
              id="endpoint"
              :data="data.endpoint ?? $t('client.notConnected')"
              :label="$t('client.endpoint')"
              :description="$t('client.endpointDesc')"
            />
          </FormGroup>
          <FormGroup>
            <FormHeading :description="$t('client.allowedIpsDesc')">
              {{ $t('general.allowedIps') }}
            </FormHeading>
            <FormNullArrayField v-model="data.allowedIps" name="allowedIps" />
          </FormGroup>
          <FormGroup>
            <FormHeading :description="$t('client.serverAllowedIpsDesc')">
              {{ $t('client.serverAllowedIps') }}
            </FormHeading>
            <FormArrayField
              v-model="data.serverAllowedIps"
              name="serverAllowedIps"
            />
          </FormGroup>
          <FormGroup v-if="globalStore.information?.firewallEnabled">
            <FormHeading :description="$t('client.firewallIpsDesc')">
              {{ $t('client.firewallIps') }}
            </FormHeading>
            <FormNullArrayField v-model="data.firewallIps" name="firewallIps" />
          </FormGroup>
          <FormGroup>
            <FormHeading :description="$t('client.dnsDesc')">
              {{ $t('general.dns') }}
            </FormHeading>
            <FormNullArrayField v-model="data.dns" name="dns" />
          </FormGroup>
          <FormGroup>
            <FormHeading>{{ $t('form.sectionAdvanced') }}</FormHeading>
            <FormNumberField
              id="mtu"
              v-model="data.mtu"
              :description="$t('client.mtuDesc')"
              :label="$t('general.mtu')"
            />
            <FormNumberField
              id="persistentKeepalive"
              v-model="data.persistentKeepalive"
              :description="$t('client.persistentKeepaliveDesc')"
              :label="$t('general.persistentKeepalive')"
            />
          </FormGroup>
          <FormGroup v-if="globalStore.information?.isAwg">
            <FormHeading>{{ $t('awg.obfuscationParameters') }}</FormHeading>

            <FormNullNumberField
              id="jC"
              v-model="data.jC"
              :label="$t('awg.jCLabel')"
              :description="$t('awg.jCDescription')"
            />
            <FormNullNumberField
              id="Jmin"
              v-model="data.jMin"
              :label="$t('awg.jMinLabel')"
              :description="$t('awg.jMinDescription')"
            />
            <FormNullNumberField
              id="Jmax"
              v-model="data.jMax"
              :label="$t('awg.jMaxLabel')"
              :description="$t('awg.jMaxDescription')"
            />

            <div class="col-span-full text-sm">* {{ $t('awg.mtuNote') }}</div>

            <FormNullTextField
              id="i1"
              v-model="data.i1"
              :label="$t('awg.i1Label')"
              :description="$t('awg.i1Description')"
            />
            <FormNullTextField
              id="i2"
              v-model="data.i2"
              :label="$t('awg.i2Label')"
              :description="$t('awg.i2Description')"
            />
            <FormNullTextField
              id="i3"
              v-model="data.i3"
              :label="$t('awg.i3Label')"
              :description="$t('awg.i3Description')"
            />
            <FormNullTextField
              id="i4"
              v-model="data.i4"
              :label="$t('awg.i4Label')"
              :description="$t('awg.i4Description')"
            />
            <FormNullTextField
              id="i5"
              v-model="data.i5"
              :label="$t('awg.i5Label')"
              :description="$t('awg.i5Description')"
            />
          </FormGroup>
          <FormGroup>
            <FormHeading :description="$t('client.hooksDescription')">
              {{ $t('client.hooks') }}
            </FormHeading>
            <FormTextArea
              id="PreUp"
              v-model="data.preUp"
              :description="$t('client.hooksLeaveEmpty')"
              :label="$t('hooks.preUp')"
            />
            <FormTextArea
              id="PostUp"
              v-model="data.postUp"
              :description="$t('client.hooksLeaveEmpty')"
              :label="$t('hooks.postUp')"
            />
            <FormTextArea
              id="PreDown"
              v-model="data.preDown"
              :description="$t('client.hooksLeaveEmpty')"
              :label="$t('hooks.preDown')"
            />
            <FormTextArea
              id="PostDown"
              v-model="data.postDown"
              :description="$t('client.hooksLeaveEmpty')"
              :label="$t('hooks.postDown')"
            />
          </FormGroup>
          <FormGroup>
            <FormHeading>{{ $t('form.actions') }}</FormHeading>
            <FormPrimaryActionField type="submit" :label="$t('form.save')" />
            <FormSecondaryActionField
              :label="$t('form.revert')"
              @click="revert"
            />
            <ClientsDeleteDialog
              trigger-class="col-span-2"
              :client-name="data.name"
              @delete="deleteClient"
            >
              <FormSecondaryActionField
                :label="$t('client.delete')"
                class="w-full"
                type="button"
                tabindex="-1"
                as="span"
              />
            </ClientsDeleteDialog>
            <ClientsConfigDialog
              trigger-class="col-span-2"
              :client-id="data.id"
            >
              <FormSecondaryActionField
                :label="$t('client.viewConfig')"
                class="w-full"
                type="button"
                tabindex="-1"
                as="span"
              />
            </ClientsConfigDialog>
          </FormGroup>
        </FormElement>
      </PanelBody>
    </Panel>
  </main>
</template>

<script lang="ts" setup>
const globalStore = useGlobalStore();

const route = useRoute();
const id = route.params.id as string;

const { data: _data, refresh } = await useFetch(`/api/client/${id}`, {
  method: 'get',
});
const data = toRef(_data.value);
const expiryMode = ref<'days' | 'date' | 'never'>('date');
const expiresInDays = ref<number>(30);
const expiresAtDate = ref<string | null>(null);

const _submit = useSubmit(
  `/api/client/${id}`,
  {
    method: 'post',
  },
  {
    revert: async (success) => {
      if (success) {
        await navigateTo('/');
      } else {
        await revert();
      }
    },
  }
);

function submit() {
  if (!data.value) {
    return;
  }

  return _submit({
    ...data.value,
    expiresAt: resolveExpiresAt(),
  });
}

async function revert() {
  await refresh();
  data.value = toRef(_data.value).value;
  hydrateExpiryInputs(data.value?.expiresAt ?? null);
}

const _deleteClient = useSubmit(
  `/api/client/${id}`,
  {
    method: 'delete',
  },
  {
    revert: async () => {
      await navigateTo('/');
    },
  }
);

function deleteClient() {
  return _deleteClient(undefined);
}

watch(
  () => data.value?.expiresAt ?? null,
  (value) => {
    hydrateExpiryInputs(value);
  },
  { immediate: true }
);

const daysPreviewDate = computed(() => {
  const expiresAt = buildIsoDateFromDays(expiresInDays.value);
  return new Date(expiresAt).toLocaleDateString();
});

function buildIsoDateFromDays(days: number) {
  const safeDays = Number.isFinite(days) ? Math.max(1, Math.floor(days)) : 1;
  return new Date(Date.now() + safeDays * 24 * 60 * 60 * 1000).toISOString();
}

function resolveExpiresAt() {
  if (expiryMode.value === 'never') {
    return null;
  }

  if (expiryMode.value === 'days') {
    return buildIsoDateFromDays(expiresInDays.value);
  }

  return expiresAtDate.value;
}

function hydrateExpiryInputs(expiresAt: string | null) {
  if (expiresAt === null) {
    expiryMode.value = 'never';
    expiresAtDate.value = null;
    expiresInDays.value = 30;
    return;
  }

  expiryMode.value = 'date';
  expiresAtDate.value = expiresAt;

  const diffMs = new Date(expiresAt).getTime() - Date.now();
  const daysLeft = Math.ceil(diffMs / (24 * 60 * 60 * 1000));
  expiresInDays.value = Math.max(1, daysLeft);
}
</script>
